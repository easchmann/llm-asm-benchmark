# jacobi2d - 2D Jacobi stencil (5-point), AVX implementation
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Repeated over tsteps:
#   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# for interior 1 <= i,j <= n-2.
#
# Register usage:
#   rbx   = n                      (callee-saved, saved/restored)
#   r15   = remaining timestep counter (callee-saved, saved/restored)
#   rdx   = A base pointer
#   rcx   = B base pointer
#   rdi   = row loop counter (reused after args are consumed)
#   r8    = src row i       (center)
#   r9    = src row i-1     (above)
#   r10   = src row i+1     (below)
#   r11   = dst row i
#   r12   = current column j           (callee-saved, saved/restored)
#   r13   = last interior column index (callee-saved, saved/restored)
#   r14   = vector loop upper bound    (callee-saved, saved/restored)
#   ymm7  = broadcast constant 0.2

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# PASS dst, src : one full sweep, dst[i][j] <- f(src[i][j-1..j+1], src[i+1][j], src[i-1][j])
# Requires: rbx = n, ymm7/xmm7 = 0.2, and \dst/\src hold base addresses.
# Clobbers: r8, r9, r10, r11, r12, r13, r14, rdi, ymm0-ymm3.
    .macro PASS dst, src
    # --- per-row pointers, positioned for row i = 1 ---
    lea     (\src,%rbx,8), %r8          # src row i   (i = 1)
    mov     \src, %r9                   # src row i-1 (row 0)
    lea     (%r8,%rbx,8), %r10          # src row i+1 (row 2)
    lea     (\dst,%rbx,8), %r11         # dst row i   (i = 1)
    mov     %rbx, %rdi
    sub     $2, %rdi                    # number of interior rows = n-2

1\@:                                    # ---- row loop ----
    mov     %rbx, %r13
    sub     $2, %r13                    # last interior column index = n-2
    mov     %rbx, %r14
    sub     $5, %r14                    # vector bound: vector j-loop runs while j <= n-5

    mov     $1, %r12                    # j = 1 (first interior column)

2\@:                                    # ---- vectorized j loop (4 doubles) ----
    cmp     %r14, %r12
    jg      3\@
    vmovupd -8(%r8,%r12,8), %ymm0       # left:   src[i][j-1 .. j+2]
    vmovupd  (%r8,%r12,8), %ymm1        # center: src[i][j   .. j+3]
    vmovupd  8(%r8,%r12,8), %ymm2       # right:  src[i][j+1 .. j+4]
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r10,%r12,8), %ymm3        # below:  src[i+1][j .. j+3]
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r9,%r12,8), %ymm0         # above:  src[i-1][j .. j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1         # * 0.2
    vmovupd %ymm1, (%r11,%r12,8)
    add     $4, %r12
    jmp     2\@

3\@:                                    # ---- scalar tail (up to 3 columns) ----
    cmp     %r13, %r12
    jg      4\@
    vmovsd  (%r8,%r12,8), %xmm0         # center
    vaddsd  -8(%r8,%r12,8), %xmm0, %xmm0  # + left
    vaddsd  8(%r8,%r12,8), %xmm0, %xmm0   # + right
    vaddsd  (%r10,%r12,8), %xmm0, %xmm0   # + below
    vaddsd  (%r9,%r12,8), %xmm0, %xmm0    # + above
    vmulsd  %xmm7, %xmm0, %xmm0           # * 0.2
    vmovsd  %xmm0, (%r11,%r12,8)
    inc     %r12
    jmp     3\@

4\@:                                    # advance all row pointers by one row
    lea     (%r8,%rbx,8), %r8
    lea     (%r9,%rbx,8), %r9
    lea     (%r10,%rbx,8), %r10
    lea     (%r11,%rbx,8), %r11
    dec     %rdi
    jnz     1\@
    .endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15                  # tsteps counter (counts down)
    mov     %rsi, %rbx                  # n
    vbroadcastsd .LC0(%rip), %ymm7    # ymm7 = 0.2 (all lanes; xmm7 shares low bits)

.Ltloop:
    PASS    %rcx, %rdx                  # B <- f(A)
    PASS    %rdx, %rcx                  # A <- B
    dec     %r15
    jnz     .Ltloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size  jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
