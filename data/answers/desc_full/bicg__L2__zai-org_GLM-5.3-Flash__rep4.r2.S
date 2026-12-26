# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s = A^T r, q = A p, A is n x m row-major (A[i*m + j]).
# GNU assembler, AT&T syntax, System V AMD64, AVX only (no AVX-512),
# no function calls, runtime sizes.
#
# Register usage:
#   %rdi = m (kept)              %rsi = n (row counter)
#   %rdx = current row of A      %rcx = s base
#   %r8  = &q[i] (advances)      %r9  = &p[0] (kept)
#   %r10 = &r[i] (advances)      %r11 = byte offset j*8 within row / zero-loop count
#   %rax = loop counters         %ymm0 = q[i] 4-lane accumulator
#   %ymm4 = r[i] broadcast       %ymm1,2,3,5,6 = temps   %ymm7 = zeros
# The stack pointer is never modified, so the 7th argument stays at 8(%rsp).

    .section .text
    .p2align 4
    .globl bicg
    .type bicg, @function

bicg:
    movq 8(%rsp), %r10            # %r10 = &r[0]  (7th argument, stack not touched)

    # ------------------------------------------------------------------
    # Zero s[0..m-1] : 4-double vector chunks, then scalar remainder.
    # ------------------------------------------------------------------
    vxorpd %ymm7, %ymm7, %ymm7    # all zeros (low 64 bits = 0.0)
    movq  %rcx, %rax              # %rax = byte cursor into s
    movq  %rdi, %r11
    shrq  $2, %r11                # number of 4-double chunks
    jz    .Lzero_tail
.Lzero_vec:
    vmovupd %ymm7, (%rax)
    addq    $32, %rax
    decq    %r11
    jnz     .Lzero_vec
.Lzero_tail:
    movq  %rdi, %r11
    andq  $3, %r11                # 0..3 remaining doubles
    jz    .Lzero_done
.Lzero_scal:
    vmovsd %xmm7, (%rax)          # store 0.0
    addq   $8, %rax
    decq   %r11
    jnz    .Lzero_scal
.Lzero_done:

    # ------------------------------------------------------------------
    # Row loop: for i = 0 .. n-1
    #   q[i]  = sum_j A[i][j]*p[j]
    #   s[j] += A[i][j]*r[i]     (j = 0 .. m-1)
    # ------------------------------------------------------------------
.Lrow:
    vxorpd %ymm0, %ymm0, %ymm0    # 4-lane dot-product accumulator for q[i]
    vbroadcastsd (%r10), %ymm4    # %ymm4 = r[i] in all lanes
    xorl   %r11d, %r11d           # %r11 = byte offset j*8 into the row (starts 0)

    movq  %rdi, %rax
    shrq  $2, %rax                # full 4-double chunks of the row
    jz    .Ltail_chk
.Lvec:
    vmovupd (%rdx,%r11), %ymm1    # A[i][j..j+3]
    vmovupd (%r9,%r11),  %ymm2    # p[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3   # A*p
    vaddpd  %ymm3, %ymm0, %ymm0   # q acc
    vmulpd  %ymm1, %ymm4, %ymm5   # A*r[i]
    vaddpd  (%rcx,%r11), %ymm5, %ymm6
    vmovupd %ymm6, (%rcx,%r11)    # s[j..j+3] += A*r[i]
    addq    $32, %r11             # = 8*(j+4); offset continuity into the tail loop
    decq    %rax
    jnz     .Lvec

.Ltail_chk:
    movq  %rdi, %rax
    andq  $3, %rax                # 0..3 leftover columns
    jz    .Lq_store
.Ltail:
    vmovsd (%rdx,%r11), %xmm1     # a = A[i][j]
    vmovsd (%r9,%r11),  %xmm2     # p[j]
    vmulsd %xmm2, %xmm1, %xmm3    # a*p[j]
    vaddsd %xmm3, %xmm0, %xmm0    # add into lane 0 of the accumulator
    vmulsd %xmm1, %xmm4, %xmm5    # a*r[i]  (low lane of %ymm4 is r[i])
    vaddsd (%rcx,%r11), %xmm5, %xmm6
    vmovsd %xmm6, (%rcx,%r11)     # s[j] += a*r[i]
    addq   $8, %r11
    decq   %rax
    jnz    .Ltail

.Lq_store:
    # horizontal sum of the 4 accumulator lanes -> q[i]
    vextractf128 $1, %ymm0, %xmm1 # %xmm1 = [x2, x3]
    vaddpd  %xmm1, %xmm0, %xmm0   # %xmm0 = [x0+x2, x1+x3]
    vpermilpd $1, %xmm0, %xmm1    # %xmm1 = [x0+x2, x1+x3] swapped -> [hi, lo]
    vaddsd  %xmm1, %xmm0, %xmm0   # lane 0 = (x0+x2) + (x1+x3) = full sum
    vmovsd  %xmm0, (%r8)          # q[i]

    leaq   (%rdx,%rdi,8), %rdx    # next row of A (A += 8*m bytes)
    addq   $8, %r8                # next element of q
    addq   $8, %r10               # next element of r
    decq   %rsi
    jnz    .Lrow

    vzeroupper
    ret

    .size bicg, .-bicg
