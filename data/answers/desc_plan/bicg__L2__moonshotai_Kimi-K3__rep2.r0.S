# bicg: s = A^T r, q = A p
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Fused single pass over A.  Register use:
#   rdi = m (fixed)            rsi = row counter (n .. 1)
#   rdx = A row base           rcx = s base (fixed)
#   r8  = q write pointer      r9  = p base (fixed)
#   r10 = r read pointer       r11 = j byte offset within row
#   rax = 8*m (full row bytes) rbx = (8*m) & -32 (vector part bytes)
#   ymm6 = r[i] broadcast      ymm5 = 4-lane q accumulator
#   ymm7 = zero (s init)

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10            # 7th argument r, read before push
        pushq   %rbx

        leaq    (,%rdi,8), %rax          # rax = 8*m      (full row, bytes)
        movq    %rax, %rbx
        andq    $-32, %rbx               # rbx = row bytes covered by ymm

        # ---- s[0 .. m-1] = 0 ----
        xorl    %r11d, %r11d
        vxorpd  %ymm7, %ymm7, %ymm7
.Lzs_vec:
        cmpq    %rbx, %r11
        jae     .Lzs_tail
        vmovupd %ymm7, (%rcx,%r11)
        addq    $32, %r11
        jmp     .Lzs_vec
.Lzs_tail:
        cmpq    %rax, %r11
        jae     .Lrow_loop
        vmovsd  %xmm7, (%rcx,%r11)
        addq    $8, %r11
        jmp     .Lzs_tail

        # ---- outer loop over rows (n >= 1, do/while is safe) ----
.Lrow_loop:
        vbroadcastsd (%r10), %ymm6       # all 4 lanes = r[i] (low lane too)
        addq    $8, %r10
        vxorpd  %ymm5, %ymm5, %ymm5      # q accumulator
        xorl    %r11d, %r11d

.Lrow_vec:                               # 4 doubles per iteration
        cmpq    %rbx, %r11
        jae     .Lrow_reduce
        vmovupd (%rdx,%r11), %ymm0       # A[i][j..j+3]
        vmulpd  %ymm6, %ymm0, %ymm3      # A * r[i]
        vmovupd (%rcx,%r11), %ymm2       # s[j..j+3]
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%r11)       # s += A * r[i]
        vmovupd (%r9,%r11), %ymm1        # p[j..j+3]
        vmulpd  %ymm0, %ymm1, %ymm1      # A * p
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $32, %r11
        jmp     .Lrow_vec

.Lrow_reduce:                            # fold ymm5 to scalar in low xmm5
        vextractf128 $1, %ymm5, %xmm4
        vaddpd  %xmm4, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5

.Lrow_tail:                              # m mod 4 leftover elements
        cmpq    %rax, %r11
        jae     .Lrow_done
        vmovsd  (%rdx,%r11), %xmm0       # A[i][j]
        vmulsd  %xmm6, %xmm0, %xmm3      # A * r[i]
        vmovsd  (%rcx,%r11), %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%r11)       # s[j] += A * r[i]
        vmulsd  (%r9,%r11), %xmm0, %xmm1 # A * p[j]
        vaddsd  %xmm1, %xmm5, %xmm5
        addq    $8, %r11
        jmp     .Lrow_tail

.Lrow_done:
        vmovsd  %xmm5, (%r8)             # q[i]
        addq    $8, %r8
        leaq    (%rdx,%rdi,8), %rdx      # advance to next row of A
        decq    %rsi
        jnz     .Lrow_loop

        vzeroupper
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
