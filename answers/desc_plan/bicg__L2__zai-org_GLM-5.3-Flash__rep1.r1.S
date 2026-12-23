# bicg -- void bicg(long m, long n, const double *A, double *s, double *q,
#                   const double *p, const double *r)
#
# Computes s = A^T r (s has m elements) and q = A p (q has n elements)
# in a single pass over the n x m row-major matrix A.
#
# System V AMD64 arguments:
#   rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p   [rbp+16] = r
#
# Per row i of A:
#   q[i] = sum_j A[i][j] * p[j]      (dot product of row i with p)
#   s[j] += A[i][j] * r[i]           (axpy of row i scaled by r[i] into s)
#
# GNU assembler, AT&T syntax. Uses AVX (no AVX-512, no FMA required).
# The scalar tail is written with VEX-encoded scalar ops to avoid any
# AVX/SSE transition penalties.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push rbp
    mov  rbp, rsp                  # frame so the 7th arg (r) sits at [rbp+16]
    push rbx
    push r12
    push r13                       # r13/r14 are callee-saved, so they must
    push r14                       # be preserved even though reloaded per row

    mov  r10, [rbp+16]             # r10 = r base
    mov  r12, rdi
    shl  r12, 3                    # r12 = row stride of A = 8*m bytes
    mov  rbx, rdx                  # rbx = moving A row pointer (starts at A)
                                   # rcx = s base, r8 = q, r9 = p
                                   # rdi = m, rsi = n (row down-counter)

row_loop:                          # ---- per row i (exactly n times, n >= 1)
    vbroadcastsd ymm0, [r10]       # ymm0 = r[i] broadcast to all lanes
    add  r10, 8                    # advance to next r element

    vxorpd ymm1, ymm1, ymm1        # dot-product accumulator = 0
    mov  r13, r9                   # r13 = moving p pointer, reset to p
    mov  r14, rcx                  # r14 = moving s pointer, reset to s
    mov  rax, rdi                  # rax = m elements remaining in this row

    cmp  rax, 4                    # vector phase only when m >= 4
    jl   scalar_tail
vector_loop:
    vmovupd ymm2, [rbx]            # A[i][j .. j+3]
    vmovupd ymm3, [r13]            # p[j .. j+3]
    vmulpd  ymm3, ymm3, ymm2       # A row * p chunk
    vaddpd  ymm1, ymm1, ymm3       # accumulate dot product
    vmulpd  ymm4, ymm2, ymm0       # A row * r[i]
    vaddpd  ymm4, ymm4, [r14]      # += s[j..j+3]
    vmovupd [r14], ymm4            # store updated s chunk
    add  rbx, 32
    add  r13, 32
    add  r14, 32
    sub  rax, 4
    cmp  rax, 4
    jge  vector_loop

scalar_tail:                       # handles (m mod 4) elements, or all of the
    test rax, rax                  # row when m < 4
    jz   reduce_dot
tail_loop:
    vmovsd xmm3, [rbx]             # A[i][j]
    vmovsd xmm2, [r13]             # p[j]
    vmulsd xmm2, xmm2, xmm3        # A[i][j] * p[j]
    vaddsd xmm1, xmm1, xmm2        # accumulate dot product
    vmulsd xmm3, xmm3, xmm0        # A[i][j] * r[i]
    vaddsd xmm3, xmm3, [r14]       # + s[j]
    vmovsd [r14], xmm3             # store s[j]
    add  rbx, 8
    add  r13, 8
    add  r14, 8
    dec  rax
    jnz  tail_loop

reduce_dot:                        # reduce 4-lane partial sums to scalar
    vextractf128 xmm2, ymm1, 1     # xmm2 = p2, p3
    vaddpd  xmm1, xmm1, xmm2       # xmm1 = p0+p2, p1+p3
    vhaddpd xmm1, xmm1, xmm1       # both lanes = p0+p1+p2+p3
    vmovsd  [r8], xmm1             # q[i] = total
    add  r8, 8                     # next q element

    add  rbx, r12                  # advance to next row of A
    dec  rsi
    jnz  row_loop

    vzeroupper
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
