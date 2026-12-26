    .text
    .globl combo_matvec
    .type combo_matvec, @function

# void combo_matvec(double *out, const double *Q, double b2, long n,
#                   double *work, const double *P, double a1, const double *xv)
#
# System V AMD64 calling convention:
#   integer/pointer args: rdi = out, rsi = Q, rdx = n, rcx = work, r8 = P, r9 = xv
#   floating-point args:  xmm0 = b2, xmm1 = a1
#
# Computes out = a1*(P*xv) + b2*(Q*xv) with column-major P and Q:
#   out[i] = sum_j ( a1*P[j*n+i] + b2*Q[j*n+i] ) * xv[j]
#
# Accumulates directly into out (work is not needed).
# Only caller-saved registers are used; no frame required.

combo_matvec:
    vbroadcastsd %xmm0, %ymm7        # ymm7 = b2 in all lanes
    vbroadcastsd %xmm1, %ymm6        # ymm6 = a1 in all lanes

    mov %rdx, %rax
    and $-4, %rax                    # rax = n rounded down to a multiple of 4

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
    cmp %rdx, %r11                   # scalar tail of the zeroing
    jae .Lcolumns
    vmovsd %xmm0, (%rdi,%r11,8)
    inc %r11
    jmp .Lzero_scalar

    # ---- for each column j: out += (a1*P[:,j] + b2*Q[:,j]) * xv[j] ----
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
    cmp %rdx, %r11                   # tail elements (n % 4)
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
    cmp %rdx, %r11
    jb .Linner_scalar_loop

.Linner_done:
    lea (%r8,%rdx,8), %r8            # advance P to next column (j+1)*n
    lea (%rsi,%rdx,8), %rsi          # advance Q to next column
    inc %r10
    cmp %rdx, %r10
    jb .Louter

    vzeroupper
    ret
    .size combo_matvec, .-combo_matvec

    .section .note.GNU-stack,"",@progbits
