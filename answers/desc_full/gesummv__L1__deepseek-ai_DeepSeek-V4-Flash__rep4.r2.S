    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10              // r10 = n
    vbroadcastsd %xmm0, %ymm8       // ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9       // ymm9 = beta

    xor     %r11, %r11              // i = 0

.row_loop:
    cmp     %r10, %r11
    jge     .done

    // Compute row pointers: &A[i][0], &B[i][0]
    mov     %r11, %rax
    imul    %r10, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r12       // r12 = &A[i][0]
    lea     (%rdx,%rax), %r13       // r13 = &B[i][0]

    // Initialize accumulators to zero
    vpxor   %ymm10, %ymm10, %ymm10  // tmp_acc (4 doubles)
    vpxor   %ymm11, %ymm11, %ymm11  // y_acc  (4 doubles)

    xor     %r14, %r14              // j = 0
    
    // Vector loop - process 4 elements at a time
    mov     %r10, %rax
    and     $~3, %rax               // rax = largest multiple of 4 <= n
    je      .vector_done
    
.vector_loop:
    vmovupd (%r12,%r14,8), %ymm0    // A[i][j..j+3]
    vmovupd (%r8,%r14,8), %ymm1     // x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm10, %ymm10

    vmovupd (%r13,%r14,8), %ymm3    // B[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm11, %ymm11

    add     $4, %r14
    cmp     %rax, %r14
    jl      .vector_loop
.vector_done:

    // Scalar remainder (0..3 elements)
.scalar_loop:
    cmp     %r14, %r10
    jge     .finish_row

    movsd   (%r12,%r14,8), %xmm0    // A[i][j]
    movsd   (%r8,%r14,8), %xmm1     // x[j]
    mulsd   %xmm1, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10   // tmp_acc[0] += A*x

    movsd   (%r13,%r14,8), %xmm2    // B[i][j]
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm11, %xmm11   // y_acc[0] += B*x

    inc     %r14
    jmp     .scalar_loop

.finish_row:
    // Reduce ymm10 (tmp_acc) to scalar
    vextractf128 $1, %ymm10, %xmm3
    vaddpd  %xmm3, %xmm10, %xmm3    // xmm3 = [t0+t2, t1+t3]
    vhaddpd %xmm3, %xmm3, %xmm3     // xmm3[0] = t0+t1+t2+t3
    
    // Reduce ymm11 (y_acc) to scalar
    vextractf128 $1, %ymm11, %xmm4
    vaddpd  %xmm4, %xmm11, %xmm4    // xmm4 = [y0+y2, y1+y3]
    vhaddpd %xmm4, %xmm4, %xmm4     // xmm4[0] = y0+y1+y2+y3

    // Store tmp[i]
    vmovsd  %xmm3, (%rcx,%r11,8)    // tmp[i] = reduced tmp_acc

    // Compute y[i] = alpha*tmp[i] + beta*y[i]
    vmulsd  %xmm8, %xmm3, %xmm0     // alpha * tmp[i]
    vmulsd  %xmm9, %xmm4, %xmm1     // beta * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r11,8)     // y[i] = ...

    inc     %r11
    jmp     .row_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gesummv, .-gesummv
