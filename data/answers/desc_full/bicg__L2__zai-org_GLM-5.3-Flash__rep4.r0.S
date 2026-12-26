# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# Computes s = A^T r  and  q = A p,
# where A is an n x m row-major matrix (A[i*m + j] = element (i,j)).
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX (no AVX-512, no calls).
#
# Register usage:
#   rdi = m                     (kept)
#   rsi = n                     (row loop counter)
#   rdx = A                     (current row base, advanced by stride)
#   r12 = s                     (callee-saved)
#   r8  = q                     (advanced one double per row)
#   r9  = p
#   r10 = r                     (from stack, advanced one double per row)
#   rbx = m * 8                 (row stride in bytes, callee-saved)
#   rax, r11, xmm/ymm0-8        scratch

.section .text
.globl bicg
.type bicg, @function

bicg:
    push rbx
    push r12

    mov  r10, [rsp + 24]        # 7th argument: r  (0=r12, 8=rbx, 16=retaddr, 24=r)
    lea  rbx, [rdi*8]           # rbx = m * 8 (row stride in bytes)
    mov  r12, rcx               # r12 = s

    # ------------------------------------------------------------------
    # Zero s[0..m-1] (s is output-only, initial contents undefined)
    # ------------------------------------------------------------------
    vxorpd ymm1, ymm1, ymm1
    mov    rax, rdi
    shr    rax, 2               # number of 4-double chunks
.Lzero_vec:
    test   rax, rax
    jz     .Lzero_tail_chk
    vmovupd [r12], ymm1
    add    r12, 32
    dec    rax
    jnz    .Lzero_vec
.Lzero_tail_chk:
    mov    rax, rdi
    and    rax, 3               # remainder (0..3 double elements)
    jz     .Lzero_done
.Lzero_tail:
    vmovsd [r12], xmm1          # low lane of ymm1 is 0.0
    add    r12, 8
    dec    rax
    jnz    .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # Per row:
    #   q[i]   += A[i][j] * p[j]   (dot product, accumulated in ymm0)
    #   s[j]   += A[i][j] * r[i]   (axpy, in-place on s)
    # ------------------------------------------------------------------
.Lrow_loop:
    vbroadcastsd ymm5, [r10]    # all lanes = r[i]
    vxorpd ymm0, ymm0, ymm0     # q accumulator (4 lanes)

    xor    r11d, r11d           # byte offset j*8 within the row
    mov    rax, rdi
    shr    rax, 2               # number of 4-double chunks

.Lvec_loop:
    test   rax, rax
    jz     .Ltail_chk
    vmovupd ymm2, [rdx + r11]   # a  = A[i][j .. j+3]
    vmovupd ymm3, [r9 + r11]    # p[j .. j+3]
    vmulpd  ymm4, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm4    # qsum += a * p
    vmulpd  ymm6, ymm2, ymm5    # a * r[i]
    vaddpd  ymm7, ymm6, [r12 + r11]   # scalar-double mem operand: no align req... (see note)
    vmovupd [r12 + r11], ymm7   # s[j .. j+3] += a * r[i]
    add    r11, 32
    dec    rax
    jnz    .Lvec_loop

.Ltail_chk:
    mov    rax, rdi
    and    rax, 3               # scalar remainder of the row
.Ltail_loop:
    test   rax, rax
    jz     .Lq_store
    vmovsd  xmm2, [rdx + r11]   # a = A[i][j]
    vmovsd  xmm3, [r9 + r11]    # p[j]
    vmulsd  xmm4, xmm2, xmm3
    vaddsd  xmm0, xmm0, xmm4    # qsum += a * p[j]
    vmulsd  xmm6, xmm2, xmm5    # a * r[i]
    vaddsd  xmm7, xmm6, [r12 + r11]
    vmovsd  [r12 + r11], xmm7   # s[j] += a * r[i]
    add    r11, 8
    dec    rax
    jnz    .Ltail_loop

.Lq_store:
    # Horizontal sum of the 4 lanes of ymm0 -> q[i]
    vextractf128 xmm1, ymm0, 1  # xmm1 = [a2, a3]
    vaddpd  xmm0, xmm0, xmm1    # xmm0 = [a0+a2, a1+a3]
    vhaddpd xmm0, xmm0, xmm0    # xmm0 lane0 = full sum
    vmovsd  [r8], xmm0          # q[i] = sum_j A[i][j] * p[j]

    add    r8,  8               # advance q
    add    rdx, rbx             # advance A to next row
    add    r10, 8               # advance r
    dec    rsi
    jnz    .Lrow_loop

    pop    r12
    pop    rbx
    vzeroupper
    ret

.size bicg, .-bicg
