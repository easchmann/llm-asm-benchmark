# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A: n x m, row-major, A[i*m + j]
# s (m elements) and q (n elements) are outputs, initially undefined.
# q[i] = sum_j A[i][j] * p[j]
# s[j] += r[i] * A[i][j] for all i, j

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r (7th arg) at 8(%rsp)
    # r10 = r, r11 = m & -4 (multiple-of-4 bound for vector loops),
    # rax = column index j, rsi = remaining row count.
    # Only caller-saved registers are used.

    mov     r10, [rsp + 8]          # r (7th argument)
    mov     r11, rdi
    and     r11, -4                 # largest multiple of 4 <= m

    # ---- 1. Clear s (m doubles) -------------------------------------
    vpxor   xmm1, xmm1, xmm1
    xor     rax, rax
    cmp     rax, r11
    jae     .Lclear_scalar
.Lclear_vec:
    vmovupd [rcx + 8*rax], ymm1     # zero 4 doubles of s
    add     rax, 4
    cmp     rax, r11
    jb      .Lclear_vec
.Lclear_scalar:
    cmp     rax, rdi
    jae     .Lclear_done
.Lclear_tail:
    vmovsd  [rcx + 8*rax], xmm1     # zero remaining doubles of s
    inc     rax
    cmp     rax, rdi
    jb      .Lclear_tail
.Lclear_done:

    # ---- 2. Loop over rows ------------------------------------------
    test    rsi, rsi
    jz      .Ldone
.Lrow:
    vxorpd  ymm2, ymm2, ymm2        # ymm2 = row dot-product accumulator
    vbroadcastsd ymm3, [r10]        # ymm3 = r[i] in all lanes

    xor     rax, rax
    cmp     rax, r11
    jae     .Lreduce
.Lvec:
    # dot product contribution
    vmovupd ymm4, [rdx + 8*rax]     # A[i][j..j+3]
    vmovupd ymm5, [r9 + 8*rax]      # p[j..j+3]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5
    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd  ymm4, ymm3, ymm4
    vaddpd  ymm4, ymm4, [rcx + 8*rax]
    vmovupd [rcx + 8*rax], ymm4
    add     rax, 4
    cmp     rax, r11
    jb      .Lvec

.Lreduce:
    # horizontal sum of ymm2 (d0,d1,d2,d3) -> xmm0 low lane
    vextractf128 xmm0, ymm2, 1      # xmm0 = d2,d3
    vaddpd  xmm0, xmm0, xmm2        # xmm0 = d2+d0, d3+d1
    vhaddpd xmm0, xmm0, xmm0        # xmm0 = sum, sum

.Lscalar:
    # scalar tail: elements j from r11 to m-1
    cmp     rax, rdi
    jae     .Lstoreq
    vmovsd  xmm1, [rdx + 8*rax]     # A[i][j]
    vmovsd  xmm5, [r9 + 8*rax]      # p[j]
    mulsd   xmm1, xmm5              # A[i][j] * p[j]
    addsd   xmm0, xmm1              # accumulate into dot product
    vmovsd  xmm4, [rcx + 8*rax]     # s[j]
    mulsd   xmm1, xmm3              # A[i][j] * r[i]  (xmm3 low lane = r[i])
    addsd   xmm4, xmm1
    vmovsd  [rcx + 8*rax], xmm4     # store s[j]
    inc     rax
    jmp     .Lscalar

.Lstoreq:
    vmovsd  [r8], xmm0              # q[i] = dot product
    add     r10, 8                  # advance r
    add     r8, 8                   # advance q
    lea     rdx, [rdx + rdi*8]      # advance A to next row (8*m bytes)
    dec     rsi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, . - bicg
