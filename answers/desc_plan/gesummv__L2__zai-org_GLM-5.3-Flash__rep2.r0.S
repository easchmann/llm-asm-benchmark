# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# y = alpha*A*x + beta*B*x
# tmp holds A*x (intermediate, written in pass 1, read in pass 2).
#
# GNU as, AT&T syntax, System V ABI, x86-64 Linux.
# Uses AVX (256-bit) for the main dot products; no AVX-512, no FMA, no calls.

    .text
    .globl  gesummv
    .p2align 6
gesummv:
    # Incoming (SysV):
    #   rdi = n
    #   xmm0 (low 64) = alpha
    #   xmm1 (low 64) = beta
    #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    #
    # Stack frame: [rsp+8] = row stride in bytes (8*n); [rsp+16] = tmp base.
    # All stack accesses are 8-byte; no calls are made, so no alignment requirement.
    sub     $32, %rsp

    vmovsd  %xmm0, %xmm6, %xmm6          # xmm6 = alpha (kept for pass 2)
    vmovsd  %xmm1, %xmm7, %xmm7          # xmm7 = beta  (kept for pass 2)

    mov     %rdi, %r11
    and     $-4, %r11                    # r11 = n & ~3 (vector-part length, elements)
    mov     %rdi, %rax
    shl     $3, %rax
    mov     %rax, 8(%rsp)                # stride = n*8 bytes
    mov     %rcx, 16(%rsp)               # save tmp base pointer

# ---------------- Pass 1: tmp[i] = A row i . x ----------------
    mov     %rdi, %r10                   # row counter

    .p2align 5
1:  vxorpd  %ymm0, %ymm0, %ymm0         # dot accumulator (vector part)
    vxorpd  %xmm5, %xmm5, %xmm5         # scalar accumulator (tail part)
    xor     %eax, %eax                   # j = 0

2:  cmp     %r11, %rax
    jae     3f
    vmovupd (%rsi,%rax,8), %ymm1        # A[i][j..j+3]
    vmovupd (%r8,%rax,8),  %ymm2        # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rax
    jmp     2b

3:  cmp     %rdi, %rax                  # scalar tail: j = n&~3 .. n-1 (0..3 iters)
    jae     4f
    vmovsd  (%rsi,%rax,8), %xmm2        # A[i][j]
    vmulsd  (%r8,%rax,8),  %xmm2, %xmm3 # * x[j]
    vaddsd  %xmm3, %xmm5, %xmm5
    inc     %rax
    jmp     3b

4:  # horizontal reduction of the 4-lane accumulator
    vextractf128 $0x1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4         # [a2+a0, a3+a1]
    vhaddpd %xmm4, %xmm4, %xmm4         # both lanes = grand total
    vaddsd  %xmm5, %xmm4, %xmm4         # add tail contribution

    vmovsd  %xmm4, (%rcx)               # tmp[i] = dot
    add     $8, %rcx
    mov     8(%rsp), %rax               # stride
    add     %rax, %rsi                  # next row of A
    dec     %r10
    jnz     1b

# ---------------- Pass 2: y[i] = alpha*tmp[i] + beta*(B row i . x) ----------------
    mov     16(%rsp), %rcx              # rcx = tmp base again
    mov     %rdi, %r10                  # row counter

    .p2align 5
1:  vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %eax, %eax

2:  cmp     %r11, %rax
    jae     3f
    vmovupd (%rdx,%rax,8), %ymm1        # B[i][j..j+3]
    vmovupd (%r8,%rax,8),  %ymm2        # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rax
    jmp     2b

3:  cmp     %rdi, %rax
    jae     4f
    vmovsd  (%rdx,%rax,8), %xmm2        # B[i][j]
    vmulsd  (%r8,%rax,8),  %xmm2, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    inc     %rax
    jmp     3b

4:  vextractf128 $0x1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4         # xmm4 = dot(B row i, x)

    vmovsd  (%rcx), %xmm2               # tmp[i]
    vmulsd  %xmm6, %xmm2, %xmm2         # alpha * tmp[i]
    vmulsd  %xmm4, %xmm7, %xmm3         # beta * dot
    vaddsd  %xmm3, %xmm2, %xmm2         # y[i]
    vmovsd  %xmm2, (%r9)

    add     $8, %rcx
    add     $8, %r9
    mov     8(%rsp), %rax               # stride
    add     %rax, %rdx                  # next row of B
    dec     %r10
    jnz     1b

    add     $32, %rsp
    vzeroupper
    ret
