    .text
    .globl combo_matvec
    .type combo_matvec, @function

# void combo_matvec(double *out, const double *Q, double b2, long n,
#                   double *work, const double *P, double a1, const double *xv)
#
#   rdi = out, rsi = Q, xmm0 = b2, rcx = n,
#   rdx = work, r8 = P, xmm1 = a1, r9 = xv
#
# Computes out = a1*(P*xv) + b2*(Q*xv), column-major matrices.
# out[i] += xv[j] * ( a1*P[j*n+i] + b2*Q[j*n+i] ) accumulated per column j.
# Only caller-saved registers are used; work is not needed.

combo_matvec:
    vbroadcastsd %xmm1, %ymm6        # ymm6 = a1 in all lanes
    vbroadcastsd %xmm0, %ymm7        # ymm7 = b2 in all lanes

    mov %rcx, %rax
    and $-4, %rax                    # rax = n rounded down to multiple of 4

    # ---- zero out[0 .. n-1] (accumulator) ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11                   # i = 0
    test %rax, %rax
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rdi,%r11,8)
    add $4, %r11
    cmp %rax, %r11
    jb .Lzero_vec
.Lzero_scalar:
    cmp %rcx, %r11
    jae .Lcolumns
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    jmp .Lzero_scalar

    # ---- for each column j ----
.Lcolumns:
    xor %r10, %r10                   # j = 0
.Louter:
    vbroadcastsd (%r9,%r10,8), %ymm4 # ymm4 = xv[j]
    vmulpd %ymm6, %ymm4, %ymm3       # ymm3 = a1 * xv[j]
    vmulpd %ymm7, %ymm4, %ymm2       # ymm2 = b2 * xv[j]

    xor %r11, %r11                   # i = 0
    test %rax, %rax
    jz .Linner_scalar
.Linner_vec:
    vmovupd (%r8,%r11,8), %ymm0      # P[j*n + i .. i+3]
    vmulpd %ymm3, %ymm0, %ymm0       # * a1*xv[j]
    vmovupd (%rsi,%r11,8), %ymm1     # Q[j*n + i .. i+3]
    vmulpd %ymm2, %ymm1, %ymm1       # * b2*xv[j]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd (%rdi,%r11,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r11,8)
    add $4, %r11
    cmp %rax, %r11
    jb .Linner_vec

.Linner_scalar:
    cmp %rcx, %r11                   # tail elements
    jae .Linner_done
.Linner_scalar_loop:
    vmovsd (%r8,%r11,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd (%rsi,%r11,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%rdi,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    cmp %rcx, %r11
    jb .Linner_scalar_loop

.Linner_done:
    lea (%r8,%rcx,8), %r8            # advance to next column of P
    lea (%rsi,%rcx,8), %rsi          # advance to next column of Q
    inc %r10
    cmp %rcx, %r10
    jb .Louter

    vzeroupper
    ret
    .size combo_matvec, .-combo_matvec

    .section .note.GNU-stack,"",@progbits
