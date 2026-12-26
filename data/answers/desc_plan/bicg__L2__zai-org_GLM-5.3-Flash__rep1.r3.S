# bicg -- void bicg(long m, long n, const double *A, double *s, double *q,
#                   const double *p, const double *r)
#
# s = A^T r   (m elements)      q = A p   (n elements)
# A is n x m row-major: A[i*m + j]. Single pass over A:
#   q[i] = sum_j A[i][j] * p[j]        (dot product of row i with p)
#   s[j] = sum_i A[i][j] * r[i]        (zero s first, then axpy row i)
#
# System V AMD64: %rdi=m  %rsi=n  %rdx=A  %rcx=s  %r8=q  %r9=p  stack:r
# GNU assembler, AT&T syntax, AVX (no AVX-512), no external calls.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbp
    mov  %rsp, %rbp                 # frame so the 7th arg (r) is at 16(%rbp)
    push %rbx
    push %r13
    push %r14

    mov  16(%rbp), %r10             # %r10 = r base
    mov  %rdx, %rbx                 # %rbx = moving A pointer (starts at A)
                                    # %rcx = s base, %r8 = q, %r9 = p
                                    # %rdi = m, %rsi = n (row down-counter)
    # ---- zero s (m doubles): s is output-only, must not accumulate garbage
    vxorpd %ymm3, %ymm3, %ymm3
    mov  %rdi, %rax                 # element counter = m
    mov  %rcx, %r14                 # moving s pointer
    cmp  $4, %rax
    jl   .Lzero_tail
.Lzero_loop:
    vmovupd %ymm3, (%r14)
    add  $32, %r14
    sub  $4, %rax
    cmp  $4, %rax
    jge  .Lzero_loop
.Lzero_tail:                        # 1..3 remaining elements, or all if m < 4
    test %rax, %rax
    jz   .Lzero_done
.Lzero_tloop:
    vmovsd %xmm3, (%r14)
    add  $8, %r14
    dec  %rax
    jnz  .Lzero_tloop
.Lzero_done:

.Lrow_loop:                         # ---- per row i (exactly n times, n >= 1)
    vbroadcastsd (%r10), %ymm0      # ymm0 = r[i] in all lanes
    add  $8, %r10                   # next r element

    vxorpd %ymm1, %ymm1, %ymm1      # dot-product accumulator = 0
    mov  %r9,  %r13                 # %r13 = moving p pointer, reset to p
    mov  %rcx, %r14                 # %r14 = moving s pointer, reset to s
    mov  %rdi, %rax                 # %rax = m elements remaining in this row

    cmp  $4, %rax                   # vector phase only when this row has >= 4
    jl   .Lscalar_tail
.Lvector_loop:
    vmovupd (%rbx), %ymm2           # A[i][j .. j+3]
    vmovupd (%r13), %ymm3           # p[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm3     # A row * p chunk
    vaddpd  %ymm3, %ymm1, %ymm1     # accumulate dot product
    vmulpd  %ymm0, %ymm2, %ymm4     # A row * r[i]
    vaddpd  (%r14), %ymm4, %ymm4    # += s[j..j+3]
    vmovupd %ymm4, (%r14)           # store updated s chunk
    add  $32, %rbx
    add  $32, %r13
    add  $32, %r14
    sub  $4, %rax
    cmp  $4, %rax
    jge  .Lvector_loop

.Lscalar_tail:                      # (m mod 4) elements, or all when m < 4
    test %rax, %rax
    jz   .Lreduce_dot
.Ltail_loop:
    vmovsd (%rbx), %xmm3            # A[i][j]
    vmovsd (%r13), %xmm2            # p[j]
    vmulsd %xmm3, %xmm2, %xmm2      # A[i][j] * p[j]
    vaddsd %xmm2, %xmm1, %xmm1      # accumulate dot product
    vmulsd %xmm0, %xmm3, %xmm3      # A[i][j] * r[i]
    vaddsd (%r14), %xmm3, %xmm3     # + s[j]
    vmovsd %xmm3, (%r14)            # store s[j]
    add  $8, %rbx
    add  $8, %r13
    add  $8, %r14
    dec  %rax
    jnz  .Ltail_loop

.Lreduce_dot:                       # reduce 4 lane partial sums to a scalar
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = p2, p3
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = p0+p2, p1+p3
    vhaddpd %xmm1, %xmm1, %xmm1     # low lane = p0+p1+p2+p3
    vmovsd  %xmm1, (%r8)            # q[i] = total
    add  $8, %r8                    # next q element

    # %rbx has already moved exactly 8*m bytes (32*floor(m/4) + 8*(m mod 4))
    # within this row, so it now points at the start of the next row.
    # No extra stride add here (that was the drift bug).
    dec  %rsi
    jnz  .Lrow_loop

    vzeroupper
    pop  %r14
    pop  %r13
    pop  %rbx
    pop  %rbp
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
