# bicg -- void bicg(long m, long n, const double *A, double *s, double *q,
#                   const double *p, const double *r)
#
#   q[i] = sum_j A[i][j] * p[j]        (dot of row i with p)   -> q has n elements
#   s[j] = sum_i A[i][j] * r[i]        (A^T r)                 -> s has m elements
# A is n x m row-major: A[i*m + j]. One pass over A: each row updates one q
# element and all m s elements.
#
# System V AMD64: %rdi=m  %rsi=n  %rdx=A  %rcx=s  %r8=q  %r9=p   stack: r
# GNU assembler, AT&T syntax; AVX/AVX2 (no AVX-512), no calls.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbp
    mov  %rsp, %rbp                 # frame: 7th argument r is at 16(%rbp)
    push %rbx
    push %r13
    push %r14

    mov  16(%rbp), %r10             # %r10 = r base
    mov  %rdx, %rbx                 # %rbx = moving A row pointer, start at A

    # ---- s starts as 0 (s is output-only with undefined initial contents)
    vxorpd %ymm3, %ymm3, %ymm3
    mov  %rdi, %rax                 # m elements to clear
    mov  %rcx, %r14
    cmp  $4, %rax
    jl   .Lzero_tail
.Lzero_loop:
    vmovupd %ymm3, (%r14)
    add  $32, %r14
    sub  $4, %rax
    cmp  $4, %rax
    jge  .Lzero_loop
.Lzero_tail:                        # 1..3 remaining (all of them when m < 4)
    test %rax, %rax
    jz   .Lzero_done
.Lzero_tloop:
    vmovsd %xmm3, (%r14)
    add  $8, %r14
    dec  %rax
    jnz  .Lzero_tloop
.Lzero_done:

    # rows: exactly n iterations (n >= 1)
.Lrow_loop:
    vbroadcastsd (%r10), %ymm0      # ymm0 = r[i] in all lanes
    add  $8, %r10                   # next r element

    vxorpd %ymm1, %ymm1, %ymm1      # 4-lane vector dot accumulator = 0
    vxorpd %xmm5, %xmm5, %xmm5      # scalar tail dot accumulator = 0
    mov  %r9,  %r13                 # %r13 = moving p pointer, reset each row
    mov  %rcx, %r14                 # %r14 = moving s pointer, reset each row
    mov  %rdi, %rax                 # %rax = m elements left in this row

    cmp  $4, %rax
    jl   .Ltail_prepare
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

    # Reduce the vector partials RIGHT NOW. This must happen before any
    # scalar (xmm-destination) VEX instruction touches ymm1, because VEX
    # scalar ops zero bits 255:128 of the destination, which would wipe
    # lanes 2/3 of ymm1 (the p2, p3 partial sums).
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = p2, p3
    vaddpd %xmm2, %xmm1, %xmm1      # lanes 0,1 = p0+p2, p1+p3

.Ltail_prepare:                     # (m mod 4) elements, or all when m < 4
    test %rax, %rax
    jz   .Ldot_reduce
.Ltail_loop:
    vmovsd (%rbx), %xmm3            # A[i][j]
    vmovsd (%r13), %xmm2            # p[j]
    vmulsd %xmm3, %xmm2, %xmm2      # A[i][j] * p[j]
    vaddsd %xmm2, %xmm5, %xmm5      # accumulate into scalar dot accumulator
    vmulsd %xmm0, %xmm3, %xmm3      # A[i][j] * r[i]
    vaddsd (%r14), %xmm3, %xmm3     # + s[j]
    vmovsd %xmm3, (%r14)            # store s[j]
    add  $8, %rbx
    add  $8, %r13
    add  $8, %r14
    dec  %rax
    jnz  .Ltail_loop

.Ldot_reduce:
    vhaddpd %xmm1, %xmm1, %xmm1     # lane0 = (p0+p2) + (p1+p3); 0 if m < 4
    vaddsd  %xmm5, %xmm1, %xmm1     # + scalar tail elements' contribution
    vmovsd  %xmm1, (%r8)            # q[i] = row dot product
    add  $8, %r8                    # next q element

    # %rbx advanced exactly 8*m bytes this row (32*floor(m/4) + 8*(m mod 4)),
    # so it already points at the start of the next row of A.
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
