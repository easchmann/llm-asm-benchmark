# ---------------------------------------------------------------------------
# heat3d(long tsteps, long n, double *A, double *B)   -- GNU as, AT&T syntax
#
# 5-point... actually 7-point 3D stencil, interior 1..n-2 in every dimension.
# Vectorized over the k axis with AVX (256-bit doubles, 4 per iteration).
#
# Layout of stack locals (after 6 pushes + sub $32):
#   0(%rsp)  : remaining tsteps
#   8(%rsp)  : m    = n - 2                 (number of interior rows/lines)
#  16(%rsp)  : nv   = number of full 4-wide vector blocks per row
#  24(%rsp)  : scnt = m - 4*nv              (scalar remainder count)
#
# Persistent registers:
#   rbx : +8*n     (row  byte stride,  j direction)
#   rbp : -8*n
#   r12 : A
#   r13 : B
#   r14 : +8*n*n   (plane byte stride, i direction)
#   r15 : -8*n*n
# ---------------------------------------------------------------------------

    .text
    .globl heat3d
    .type heat3d, @function

# --------------------------------------------------------------------------
# PASS SRC, DST : for every interior (i,j) compute the stencil row from SRC
#                 and store it into DST, using the exact operation order of
#                 the reference expression:
#   DST = c + 0.125*((ip - 2c) + im)
#           + 0.125*((jp - 2c) + jm)
#           + 0.125*((r  - 2c) + l)
# --------------------------------------------------------------------------
    .macro PASS SRC, DST
    mov    %\SRC, %r8
    add    %r14, %r8               # r8 = plane pointer, i = 1
    mov    %\DST, %r9
    add    %r14, %r9               # r9 = dst  plane pointer, i = 1
    mov    8(%rsp), %rdi           # i loop count = m
5:
    mov    %r8, %rcx               # rcx = center row (j=1), k=0 element
    add    %rbx, %rcx
    mov    %r9, %rdx
    add    %rbx, %rdx
    mov    8(%rsp), %r11           # j loop count = m
6:
    # ---- inner kernel over k for this (i,j) row ----
    mov    %rcx, %r10
    add    $8, %r10                # r10 -> center element k = 1
    mov    %rdx, %rsi
    add    $8, %rsi                # rsi -> dst element k = 1

    mov    16(%rsp), %rax          # number of full 4-wide blocks
    test   %rax, %rax
    je     2f
1:
    vmovupd (%r10), %ymm0          # c
    vaddpd  %ymm0, %ymm0, %ymm7    # 2c (exact)
#   k-dimension term: (A[k+1] - 2c) + A[k-1]
    vmovupd 8(%r10), %ymm1         # r
    vsubpd  %ymm7, %ymm1, %ymm1
    vmovupd -8(%r10), %ymm2        # l
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1   # *0.125  -> tK
#   i-dimension term: (A[i+1] - 2c) + A[i-1]
    vmovupd (%r10,%r14), %ymm2     # ip (r14 = +plane stride)
    vsubpd  %ymm7, %ymm2, %ymm2
    vmovupd (%r10,%r15), %ymm3     # im (r15 = -plane stride)
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2   # -> tI
#   j-dimension term: (A[j+1] - 2c) + A[j-1]
    vmovupd (%r10,%rbx), %ymm3     # jp (rbx = +row stride)
    vsubpd  %ymm7, %ymm3, %ymm3
    vmovupd (%r10,%rbp), %ymm4     # jm (rbp = -row stride)
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3   # -> tJ
#   c + tI + tJ + tK
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    add    $32, %r10
    add    $32, %rsi
    dec    %rax
    jnz    1b
2:
    # ---- scalar remainder (< 4 elements) ----
    mov    24(%rsp), %rax
    test   %rax, %rax
    je     4f
3:
    vmovsd (%r10), %xmm0           # c
    vaddsd %xmm0, %xmm0, %xmm7     # 2c
    vmovsd 8(%r10), %xmm1          # r
    vsubsd %xmm7, %xmm1, %xmm1
    vaddsd -8(%r10), %xmm1, %xmm1  # + l
    vmulsd %xmm14, %xmm1, %xmm1    # tK
    vmovsd (%r10,%r14), %xmm2      # ip
    vsubsd %xmm7, %xmm2, %xmm2
    vaddsd (%r10,%r15), %xmm2, %xmm2
    vmulsd %xmm14, %xmm2, %xmm2    # tI
    vmovsd (%r10,%rbx), %xmm3      # jp
    vsubsd %xmm7, %xmm3, %xmm3
    vaddsd (%r10,%rbp), %xmm3, %xmm3
    vmulsd %xmm14, %xmm3, %xmm3    # tJ
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)

    add    $8, %r10
    add    $8, %rsi
    dec    %rax
    jnz    3b
4:
    # ---- end of row kernel ----
    add    %rbx, %rcx              # next interior row (j+1)
    add    %rbx, %rdx
    dec    %r11
    jnz    6b
    add    %r14, %r8               # next interior plane (i+1)
    add    %r14, %r9
    dec    %rdi
    jnz    5b
    .endm

# --------------------------------------------------------------------------
    heat3d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # save args / precompute
    mov    %rdi, (%rsp)            # tsteps
    mov    %rdx, %r12              # A
    mov    %rcx, %r13              # B
    lea    -2(%rsi), %rax
    mov    %rax, 8(%rsp)           # m = n - 2

    mov    %rsi, %rbx
    shl    $3, %rbx                # rbx = +8*n   (row byte stride)
    mov    %rbx, %rbp
    neg    %rbp                    # rbp = -8*n
    mov    %rsi, %r14
    imul   %rsi, %r14              # n*n
    shl    $3, %r14                # r14 = +8*n*n (plane byte stride)
    mov    %r14, %r15
    neg    %r15                    # r15 = -8*n*n

    # nv = (n >= 6) ? ((n-6)>>2)+1 : 0
    cmp    $6, %rsi
    jl     .Lnv0
    lea    -6(%rsi), %rax
    shr    $2, %rax
    inc    %rax
    jmp    .Lnvdone
.Lnv0:
    xor    %eax, %eax
.Lnvdone:
    mov    %rax, 16(%rsp)          # nv

    # scnt = m - 4*nv
    mov    8(%rsp), %rax
    mov    16(%rsp), %rcx
    shl    $2, %rcx
    sub    %rcx, %rax
    mov    %rax, 24(%rsp)          # scnt

    # constant 0.125 in all lanes of ymm14
    vbroadcastsd .Lc125(%rip), %ymm14

    # ------------------------- time-step loop --------------------------
.Ltime_loop:
    PASS   r12, r13                # B <- stencil(A)
    PASS   r13, r12                # A <- stencil(B)   (updated B)
    decq   (%rsp)                  # tsteps--
    jnz    .Ltime_loop

    vzeroupper
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size  heat3d, .-heat3d

    .section .rodata
.Lc125:
    .double 0.125
