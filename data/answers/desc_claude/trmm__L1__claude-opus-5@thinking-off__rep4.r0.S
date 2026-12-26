    .text
    .globl trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # broadcast alpha into ymm15
    vbroadcastsd %xmm0, %ymm15

    mov     %rdi, %r8            # m
    mov     %rsi, %r9            # n
    mov     %rdx, %r10           # A
    mov     %rcx, %r11           # B

    mov     %r9, %rbx
    shl     $3, %rbx             # row stride of B in bytes = n*8

    xor     %r12, %r12           # i = 0
    mov     %r11, %r13           # &B[i][0]

.Lrow_loop:
    # ---------------------------------------------------------------
    # Process row i:  B[i][:] = alpha*(B[i][:] + sum_{k=i+1}^{m-1} A[k][i]*B[k][:])
    # r13 = &B[i][0]
    # ---------------------------------------------------------------
    xor     %r14, %r14           # j = 0 (column index)

    # number of columns handled by 4-wide vector loop: n & ~3
    mov     %r9, %r15
    and     $-4, %r15            # n4

    test    %r15, %r15
    je      .Ltail_setup

.Lcol_vec_loop:
    # load B[i][j..j+3]
    lea     (%r13,%r14,8), %rax
    vmovupd (%rax), %ymm0

    # k loop: k from i+1 to m-1
    lea     1(%r12), %rcx        # k = i+1
    cmp     %r8, %rcx
    jge     .Lkvec_done

    # pA = &A[k][i] = A + (k*m + i)*8
    mov     %rcx, %rdx
    imul    %r8, %rdx
    add     %r12, %rdx
    lea     (%r10,%rdx,8), %rsi  # pA

    # pB = &B[k][j] = B + k*n*8 + j*8
    mov     %rcx, %rdx
    imul    %rbx, %rdx
    lea     (%r11,%rdx), %rdi
    lea     (%rdi,%r14,8), %rdi  # pB

    mov     %r8, %rdx
    shl     $3, %rdx             # m*8  (A row stride)

.Lkvec_loop:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add     %rdx, %rsi
    add     %rbx, %rdi
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lkvec_loop

.Lkvec_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    lea     (%r13,%r14,8), %rax
    vmovupd %ymm0, (%rax)

    add     $4, %r14
    cmp     %r15, %r14
    jl      .Lcol_vec_loop

.Ltail_setup:
    cmp     %r9, %r14
    jge     .Lrow_next

.Lcol_sca_loop:
    lea     (%r13,%r14,8), %rax
    vmovsd  (%rax), %xmm0

    lea     1(%r12), %rcx        # k = i+1
    cmp     %r8, %rcx
    jge     .Lksca_done

    mov     %rcx, %rdx
    imul    %r8, %rdx
    add     %r12, %rdx
    lea     (%r10,%rdx,8), %rsi  # &A[k][i]

    mov     %rcx, %rdx
    imul    %rbx, %rdx
    lea     (%r11,%rdx), %rdi
    lea     (%rdi,%r14,8), %rdi  # &B[k][j]

    mov     %r8, %rdx
    shl     $3, %rdx

.Lksca_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    add     %rdx, %rsi
    add     %rbx, %rdi
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lksca_loop

.Lksca_done:
    vmulsd  %xmm15, %xmm0, %xmm0
    lea     (%r13,%r14,8), %rax
    vmovsd  %xmm0, (%rax)

    inc     %r14
    cmp     %r9, %r14
    jl      .Lcol_sca_loop

.Lrow_next:
    add     %rbx, %r13
    inc     %r12
    cmp     %r8, %r12
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
