    .file   "gemm.S"
    .globl  gemm
    .type   gemm, @function
    .p2align 4

# Arguments (System V ABI, x86-64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $32, %rsp

    # Save alpha and beta to stack for repeated use
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta

    # Save the pointer arguments to callee-saved registers
    # Args: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=rcx, A=r8, B=r9
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %r15         # r15 = C
    movq    %r8, %rbx          # rbx = A

    # Use r11 for B (caller-saved, we just use it within our function)
    # But to be safe, let's save r9 to a local slot or use a different register.
    # Actually, r9 is caller-saved, so we can destroy it. Let's use r11.
    movq    %r9, %r11          # r11 = B

    # Now:
    # r12 = ni, r13 = nj, r14 = nk
    # r15 = C, rbx = A, r11 = B
    # alpha at -8(%rbp), beta at -16(%rbp)

    xorq    %r10, %r10         # i = 0

.Louter:
    cmpq    %r12, %r10
    jge     .Ldone

    # C_row = C + i * nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rdi      # rdi = &C[i*nj]

    # A_row = A + i * nk
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rsi     # rsi = &A[i*nk]

    # Multiply C row by beta
    movsd   -16(%rbp), %xmm2
    xorq    %r8, %r8                 # j = 0
.Lbeta:
    cmpq    %r13, %r8
    jge     .Lbeta_done
    movsd   (%rdi,%r8,8), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi,%r8,8)
    incq    %r8
    jmp     .Lbeta
.Lbeta_done:

    # k loop
    xorq    %rdx, %rdx               # k = 0
.Lk:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # a = A[i*nk + k]
    movsd   (%rsi,%rdx,8), %xmm3     # xmm3 = A[i*nk+k]
    # alpha * a
    movsd   -8(%rbp), %xmm4
    mulsd   %xmm3, %xmm4             # xmm4 = alpha * A[i*nk+k]

    # B_row = B + k * nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %rax      # rax = &B[k*nj]

    # j loop
    xorq    %rcx, %rcx               # j = 0
.Lj:
    cmpq    %r13, %rcx
    jge     .Lj_done
    # C[i*nj+j] += xmm4 * B[k*nj+j]
    movsd   (%rax,%rcx,8), %xmm5     # xmm5 = B[k*nj+j]
    mulsd   %xmm4, %xmm5
    movsd   (%rdi,%rcx,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lj
.Lj_done:

    incq    %rdx
    jmp     .Lk
.Lk_done:

    incq    %r10
    jmp     .Louter
.Ldone:
    addq    $32, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret

    .size gemm, .-gemm
