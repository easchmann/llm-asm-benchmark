# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   q[i] = sum_j A[i*m + j] * p[j]     (A   * p)
#   s[j] = sum_i A[i*m + j] * r[i]     (A^T * r)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# AVX1 only (no AVX-512). No external calls.
#
# Register map (per System V):
#   rdi = m          (kept, loop-invariant)
#   rsi = n          -> copied to r12 (row counter)
#   rdx = A          -> current row base, advanced by m*8 each row
#   rcx = s base     (accumulation target)
#   r8  = q current  (advanced by 8 each row)
#   r9  = p          -> copied to rbx
#   7th arg r (on the stack) -> r13, advanced by 8 each row

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbx
    push    %r12
    push    %r13                    # callee-saved regs used

    # r is the 7th argument = first stack argument:
    # located at entry_rsp+8; after three pushes that is rsp+32.
    mov     32(%rsp), %r13          # r13 -> r[0]
    mov     %r9,  %rbx              # rbx -> p
    mov     %rsi, %r12              # r12 = row counter (n)

    # ------------------------------------------------------------------
    # Zero s[0 .. m-1]
    # ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rcx, %r11              # dest = s
    mov     %rdi, %rax
    and     $-4, %rax               # bytes of full 4-double groups
    jz      .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%r11)
    add     $32, %r11
    sub     $4, %rax
    jnz     .Lz_vec
.Lz_tail:
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lz_done
    vxorpd  %xmm1, %xmm1, %xmm1
.Lz_one:
    vmovsd  %xmm1, (%r11)
    add     $8, %r11
    sub     $1, %rax
    jnz     .Lz_one
.Lz_done:

    # ------------------------------------------------------------------
    # Row loop:  q[i] = dot(A row i, p) ;  s[j] += A[i][j] * r[i]
    # ------------------------------------------------------------------
.Lrow:
    # ---------------- q[i] = dot(A[i][:], p) ----------------
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 partial sums)
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar accumulator (separate)
    mov     %rdi, %r10
    and     $-4, %r10               # number of doubles handled vector-wise
    xor     %eax, %eax              # j = 0
    cmp     %r10, %rax
    jae     .Lq_h
.Lq_vec:
    vmovupd (%rdx,%rax,8), %ymm1    # A[i][j .. j+3]
    vmovupd (%rbx,%rax,8), %ymm2    # p[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lq_vec
.Lq_h:
    # horizontal sum of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1   # [l2, l3]
    vaddpd  %xmm1, %xmm0, %xmm0     # [l0+l2, l1+l3]
    vpermilpd $1, %xmm0, %xmm1      # low half = l1+l3
    vaddsd  %xmm1, %xmm0, %xmm0     # (l0+l2) + (l1+l3)
    # scalar remainder j = (m & ~3) .. m-1
    mov     %rdi, %rsi
    and     $3, %rsi
    jz      .Lq_store
.Lq_scalar:
    vmovsd  (%rdx,%rax,8), %xmm3    # A[i][j]
    vmovsd  (%rbx,%rax,8), %xmm4    # p[j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    add     $1, %rax
    sub     $1, %rsi
    jnz     .Lq_scalar
    vaddsd  %xmm6, %xmm0, %xmm0
.Lq_store:
    vmovsd  %xmm0, (%r8)
    add     $8, %r8                 # next q element

    # ---------------- s[j] += A[i][j] * r[i] ----------------
    vbroadcastsd (%r13), %ymm2      # broadcast r[i] (low lane = r[i])
    add     $8, %r13                # advance r
    mov     %rdi, %rsi
    and     $-4, %rsi
    xor     %eax, %eax              # j = 0
    cmp     %rsi, %rax
    jae     .Ls_tail
.Ls_vec:
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1             # A * r
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1     # += s[j..j+3]
    vmovupd %ymm1, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %rsi, %rax
    jb      .Ls_vec
.Ls_tail:
    mov     %rdi, %rsi
    and     $3, %rsi
    jz      .Ls_next
.Ls_scalar:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm2, %xmm1             # A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1     # += s[j]
    vmovsd  %xmm1, (%rcx,%rax,8)
    add     $1, %rax
    sub     $1, %rsi
    jnz     .Ls_scalar
.Ls_next:
    lea     (%rdx,%rdi,8), %rdx     # A += m  (next row, row-major)
    sub     $1, %r12
    jnz     .Lrow

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
