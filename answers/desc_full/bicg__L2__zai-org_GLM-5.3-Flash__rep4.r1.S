# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r and q = A p, where A is an n x m row-major matrix
# (element (i,j) is A[i*m + j]).  s = A^T r means s(j) = sum_i A[i][j]*r[i].
#
# GNU assembler (GAS), AT&T syntax, System V AMD64.
# AVX only (SSE2/AVX; no AVX-512, no external calls).
#
# Register assignment:
#   %rdi = m (kept)              %rsi = n (row counter)
#   %rdx = current row of A      %rcx = scratch (zeroing count)
#   %r8  = &q[i]                 %r9  = &p[0] (fixed)
#   %r10 = &r[i]                 %r12 = &s[0] (fixed)  [callee-saved]
#   %rbx = 8*m row stride        [callee-saved]
#   %rax, %r11, %ymm0-7          scratch
#
# Per row i:
#   q[i] = sum_j A[i][j]*p[j]   (accumulated in %ymm0, horizontally reduced)
#   s[j] += A[i][j]*r[i]        (in-place 4-wide FMA-free mul/add)

    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbx
    pushq %r12

    movq 24(%rsp), %r10           # %r10 = &r[0]  (7th argument is at 24(%rsp):
                                  # 0=saved r12, 8=saved rbx, 16=retaddr, 24=arg7)
    leaq 0(,%rdi,8), %rbx         # %rbx = 8*m : row stride of A in bytes
    movq %rcx, %r12               # %r12 = &s[0]

    # ------------------------------------------------------------------
    # Zero s[0..m-1]: 16-byte-vector chunks, then scalar remainder.
    # ------------------------------------------------------------------
    vxorpd %ymm1, %ymm1, %ymm1    # %ymm1 = four 0.0 doubles
    movq  %r12, %rax              # %rax = byte cursor into s
    movq  %rdi, %rcx
    shrq  $2, %rcx                # number of 4-double chunks
    jz    .Lzero_tail
.Lzero_vec:
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Lzero_vec
.Lzero_tail:
    movq  %rdi, %rcx
    andq  $3, %rcx                # 0..3 remaining doubles
    jz    .Lzero_done
.Lzero_scal:
    vmovsd %xmm1, (%rax)          # low lane of %xmm1 is 0.0
    addq   $8, %rax
    decq   %rcx
    jnz    .Lzero_scal
.Lzero_done:

    # ------------------------------------------------------------------
    # Row loop: i = n-1 .. 0
    # ------------------------------------------------------------------
.Lrow_loop:
    xorl  %r11d, %r11d            # %r11 = byte offset j*8 within the row
    vbroadcastsd (%r10), %ymm5    # all 4 lanes = r[i]
    vxorpd %ymm0, %ymm0, %ymm0    # q accumulator (4 partial sums)

    movq  %rdi, %rax
    shrq  $2, %rax                # 4-double chunks per row
    jz    .Ltail_chk
.Lvec_loop:
    vmovupd (%rdx,%r11), %ymm2    # a  = A[i][j..j+3]
    vmovupd (%r9,%r11),  %ymm3    # p  = p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm4   # a * p
    vaddpd  %ymm4, %ymm0, %ymm0   # acc += a*p
    vmulpd  %ymm2, %ymm5, %ymm6   # a * r[i]
    vaddpd  (%r12,%r11), %ymm6, %ymm7   # s[j..j+3] + a*r[i]
    vmovupd %ymm7, (%r12,%r11)    # store back (unaligned OK)
    addq    $32, %r11
    decq    %rax
    jnz     .Lvec_loop

.Ltail_chk:
    movq  %rdi, %rax
    andq  $3, %rax                # scalar remainder of the row
    jz    .Lq_store
.Ltail_loop:
    vmovsd (%rdx,%r11), %xmm2     # a = A[i][j]
    vmovsd (%r9,%r11),  %xmm3     # p[j]
    vmulsd %xmm3, %xmm2, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0    # low lane of %ymm0 accumulates a*p[j]
    vmulsd %xmm2, %xmm5, %xmm6    # a * r[i]
    vaddsd (%r12,%r11), %xmm6, %xmm7
    vmovsd %xmm7, (%r12,%r11)     # s[j] += a * r[i]
    addq   $8, %r11
    decq   %rax
    jnz    .Ltail_loop

.Lq_store:
    # Horizontal sum of the 4 lanes of %ymm0 -> q[i]
    vextractf128 $1, %ymm0, %xmm1 # %xmm1 = [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm0   # [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   # lane 0 = full sum of 4 partial sums
    vmovsd  %xmm0, (%r8)          # q[i] = sum_j A[i][j]*p[j]

    addq  $8, %r8                 # next q element
    addq  %rbx, %rdx              # next row of A
    addq  $8, %r10                # next r element
    decq  %rsi
    jnz   .Lrow_loop

    vzeroupper
    popq  %r12
    popq  %rbx
    ret

    .size bicg, .-bicg
