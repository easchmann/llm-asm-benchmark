    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (double*)
    #   rcx = x (double*)
    #   r8  = y (double*)
    #   r9  = tmp (double*)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack to 16 bytes

    movq    %rdi, %r12         # r12 = m
    movq    %rsi, %r13         # r13 = n
    movq    %rdx, %r14         # r14 = A
    movq    %rcx, %r15         # r15 = x
    movq    %r8, %rbx          # rbx = y
    movq    %r9, %r10          # r10 = tmp

    # First loop: for (j = 0; j < n; j++) y[j] = 0.0;
    xorl    %eax, %eax
.Lzero_y:
    cmpq    %r13, %rax
    jge     .Lzero_y_done
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_y
.Lzero_y_done:

    # Main loop over i from 0 to m-1
    xorl    %r11d, %r11d       # r11d = i
.Lloop_i:
    cmpq    %r12, %r11
    jge     .Ldone

    # Compute tmp[i] = sum_{j} A[i*n+j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0   # acc = 0
    movq    %r13, %rax             # j = n
    testq   %rax, %rax
    jle     .Lstore_tmp

    # Vectorized accumulation: process 4 elements at a time
    xorl    %ecx, %ecx             # j = 0
    movq    %r11, %rdx
    imulq   %r13, %rdx            # rdx = i*n
    leaq    (%r14,%rdx,8), %r8    # ptr to A[i][0]
    movq    %r15, %r9             # ptr to x

    # Handle 4-element blocks
.Laccum4:
    cmpq    %r13, %rcx
    jge     .Laccum_done
    leaq    4(%rcx), %rax
    cmpq    %r13, %rax
    jg      .Laccum_tail

    vmovupd (%r8,%rcx,8), %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rcx
    jmp     .Laccum4

.Laccum_tail:
    # Handle remaining elements (j < n)
.Laccum_single:
    cmpq    %r13, %rcx
    jge     .Laccum_done
    movsd   (%r8,%rcx,8), %xmm1
    movsd   (%r9,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Laccum_single

.Laccum_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)   # tmp[i] = result

.Lstore_tmp:
    # Now update y[j] += A[i*n+j] * tmp[i]
    vmovsd  (%r10,%r11,8), %xmm0   # tmp[i]
    vbroadcastsd %xmm0, %ymm3      # broadcast tmp[i] to all lanes

    # Vectorized update: process 4 elements at a time
    xorl    %ecx, %ecx             # j = 0
    movq    %r11, %rdx
    imulq   %r13, %rdx            # rdx = i*n
    leaq    (%r14,%rdx,8), %r8    # ptr to A[i][0]
    movq    %rbx, %r9             # ptr to y

.Lupdate4:
    cmpq    %r13, %rcx
    jge     .Lupdate_done
    leaq    4(%rcx), %rax
    cmpq    %r13, %rax
    jg      .Lupdate_tail

    vmovupd (%r8,%rcx,8), %ymm1    # A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm2    # y[j..j+3]
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lupdate4

.Lupdate_tail:
.Lupdate_single:
    cmpq    %r13, %rcx
    jge     .Lupdate_done
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%r9,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lupdate_single

.Lupdate_done:
    incq    %r11
    jmp     .Lloop_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
