    .file   "jacobi2d.S"
    .text

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep is two stencil passes (A->B, then B->A).  We run one
# generic 5-point-stencil pass 2*tsteps times, swapping src/dst pointers
# after every pass.
#
# Register use inside the loops:
#   rdi  = pass counter (2*tsteps)
#   rsi  = m = n-2 (interior width/height; low 2 bits give the remainder)
#   rdx  = src pointer        rcx  = dst pointer (swapped each pass)
#   r8   = interior row counter (counts m down to 1)
#   r9   = moving pointer to src element (i,j)
#   r10  = row stride in bytes = 8*n
#   r11  = -8*n
#   rbx  = moving pointer to dst element (i,j)   (callee-saved: pushed)
#   r12  = per-row end pointer for the 4-wide vector loop (callee-saved)
#   ymm14/xmm14 = 0.2 broadcast to all lanes
#   ymm0/xmm0   = stencil accumulator

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12

    add     %rdi, %rdi                  # passes = 2*tsteps  (tsteps >= 1)
    sub     $2, %rsi                    # m = n - 2          (m >= 1)
    lea     16(,%rsi,8), %r10           # stride = 8*m + 16 = 8*n bytes
    mov     %r10, %r11
    neg     %r11                        # r11 = -8*n
    vbroadcastsd .LC0(%rip), %ymm14     # all lanes = 0.2 (xmm14 = low 2)

.Lpass:
    mov     %rsi, %r8                   # interior row counter = m
    lea     8(%rdx,%r10), %r9           # r9 = &src[1][1]
    lea     8(%rcx,%r10), %rbx          # rbx = &dst[1][1]
    mov     %rsi, %rax
    and     $-4, %rax                   # columns handled by 4-wide blocks
    lea     (%r9,%rax,8), %r12          # vector-loop end for this row

    # ---------------- row loop: one iteration per interior row -------------
.Lrow:
    # 4-wide (AVX) loop over full blocks of columns
    cmp     %r12, %r9
    jae     .Lvecdone
.Lvec:
    vmovupd (%r9), %ymm0                # A[i][j]
    vaddpd  -8(%r9), %ymm0, %ymm0       # + A[i][j-1]
    vaddpd   8(%r9), %ymm0, %ymm0       # + A[i][j+1]
    vaddpd   (%r9,%r10), %ymm0, %ymm0   # + A[i+1][j]
    vaddpd   (%r9,%r11), %ymm0, %ymm0   # + A[i-1][j]
    vmulpd  %ymm14, %ymm0, %ymm0        # * 0.2
    vmovupd %ymm0, (%rbx)
    add     $32, %r9
    add     $32, %rbx
    cmp     %r12, %r9
    jb      .Lvec
.Lvecdone:

    # 2-wide (SSE-class, AVX-encoded) step if (m & 2)
    test    $2, %rsi
    jz      .Lnosse
    vmovupd (%r9), %xmm0
    vaddpd  -8(%r9), %xmm0, %xmm0
    vaddpd   8(%r9), %xmm0, %xmm0
    vaddpd   (%r9,%r10), %xmm0, %xmm0
    vaddpd   (%r9,%r11), %xmm0, %xmm0
    vmulpd  %xmm14, %xmm0, %xmm0
    vmovupd %xmm0, (%rbx)
    add     $16, %r9
    add     $16, %rbx
.Lnosse:

    # scalar step if (m & 1)
    test    $1, %rsi
    jz      .Lnoscalar
    vmovsd  (%r9), %xmm0
    vaddsd  -8(%r9), %xmm0, %xmm0
    vaddsd   8(%r9), %xmm0, %xmm0
    vaddsd   (%r9,%r10), %xmm0, %xmm0
    vaddsd  (%r9,%r11), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    add     $8, %r9
    add     $8, %rbx
.Lnoscalar:

    add     $16, %r9                    # now at right border col; +16 ->
    add     $16, %rbx                   # column 1 of the next row
    add     %r10, %r12                  # next row's vector-loop end
    dec     %r8
    jnz     .Lrow
    # -----------------------------------------------------------------------

    xchg    %rdx, %rcx                  # swap src <-> dst roles
    dec     %rdi
    jnz     .Lpass

    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
