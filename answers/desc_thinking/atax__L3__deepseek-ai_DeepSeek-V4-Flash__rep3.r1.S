    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx

    # Save arguments
    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # x
    mov     %r8, %rbx         # y
    # r9 -> tmp

    # Initialize tmp to zeros
    xor     %rax, %rax
    mov     %r12, %rcx
    test    %rcx, %rcx
    je      .done_init
.init_loop:
    movsd   %xmm0, (%r9,%rax,8)
    inc     %rax
    cmp     %rax, %rcx
    jne     .init_loop
.done_init:

    # Compute tmp = A * x
    xor     %r10, %r10        # i = 0 (row index)
.row_loop:
    cmp     %r12, %r10
    jge     .row_loop_done

    # Vector initial accumulation (zero)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xor     %r11, %r11        # j = 0 (col index)
    mov     %r13, %rax        # n
    # Check if n >= 8 for vectorizable part
    mov     %rax, %rcx
    shr     $3, %rcx          # n/8 (number of complete 8-vector chunks)
    test    %rcx, %rcx
    je      .start_scalar    # if n < 8, go directly to scalar

    mov     %r13, %rdx        # n (for scalar tail)
    and     $7, %rdx          # n % 8
    mov     %r13, %rsi        # n
    sub     %rdx, %rsi        # vector_end = n - (n%8)

.vector_col_loop:
    cmp     %rsi, %r11
    jge     .scalar_tail

    # Load x[j..j+3] and x[j+4..j+7]
    vmovupd (%r15,%r11,8), %ymm2
    vmovupd 32(%r15,%r11,8), %ymm3

    # Load A[i*n+j..j+3] and A[i*n+j+4..j+7]
    imul    %r13, %r10, %rax
    add     %r11, %rax
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd 32(%r14,%rax,8), %ymm5

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    add     $8, %r11
    jmp     .vector_col_loop

.start_scalar:
    xor     %edx, %edx        # scalar_count = 0 (no vector part)
    xor     %esi, %esi        # start index = 0

.scalar_tail:
    # Horizontal sum of ymm0 + ymm1
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = sum of both vectors
    vextractf128  $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add scalar remainder to accumulated result
    test    %rdx, %rdx
    je      .no_scalar_rem1
    
    mov     %rsi, %rax        # start index = vector_end
    vxorpd  %xmm1, %xmm1, %xmm1
.scalar_rem_loop1:
    cmp     %r13, %rax
    jge     .scalar_rem_done1

    movsd   (%r15,%rax,8), %xmm2
    imul    %r13, %r10, %rbx
    add     %rax, %rbx
    movsd   (%r14,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    inc     %rax
    jmp     .scalar_rem_loop1
.scalar_rem_done1:
    vaddsd  %xmm1, %xmm0, %xmm0

.no_scalar_rem1:
    movsd   %xmm0, (%r9,%r10,8)

    inc     %r10
    jmp     .row_loop
.row_loop_done:

    # Now compute y = A^T * tmp
    xor     %r10, %r10        # j = 0 (output index)
.out_col_loop:
    cmp     %r13, %r10
    jge     .out_done

    vxorpd  %ymm0, %ymm0, %ymm0   # scalar accumulator (in first lane)
    vxorpd  %ymm1, %ymm1, %ymm1

    xor     %r11, %r11        # i = 0
    mov     %r12, %rax        # m
    mov     %rax, %rcx
    shr     $3, %rcx
    test    %rcx, %rcx
    je      .start_scalar_out

    mov     %r12, %rdx
    and     $7, %rdx
    mov     %r12, %rsi
    sub     %rdx, %rsi

.vector_out_loop:
    cmp     %rsi, %r11
    jge     .scalar_out_tail

    # Load tmp[i..i+3] and tmp[i+4..i+7]
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3

    # Load A[i*n+j] at column j for these rows
    imul    %r13, %r11, %rax
    add     %r10, %rax
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd 32(%r14,%rax,8), %ymm5

    vmulpd  %ymm2, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    add     $8, %r11
    jmp     .vector_out_loop

.start_scalar_out:
    xor     %edx, %edx        # scalar_count = 0
    xor     %esi, %esi        # start index = 0

.scalar_out_tail:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    test    %rdx, %rdx
    je      .no_scalar_rem2

    mov     %rsi, %rax
    vxorpd  %xmm1, %xmm1, %xmm1
.scalar_out_rem:
    cmp     %r12, %rax
    jge     .scalar_out_rem_done

    movsd   (%r9,%rax,8), %xmm2
    imul    %r13, %rax, %rbx
    add     %r10, %rbx
    movsd   (%r14,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    inc     %rax
    jmp     .scalar_out_rem
.scalar_out_rem_done:
    vaddsd  %xmm1, %xmm0, %xmm0

.no_scalar_rem2:
    movsd   %xmm0, (%r8,%r10,8)

    inc     %r10
    jmp     .out_col_loop
.out_done:

    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size   atax, .-atax
