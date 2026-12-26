# jacobi2d.S — Jacobi 2D 5-point stencil, GNU assembler, AT&T syntax, x86-64 SysV
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# A and B are n x n row-major matrices, element (i,j) at index i*n + j.
# Per tstep:
#   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
#   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
# for 1 <= i,j <= n-2. Borders are never written.
#
# Bug fix in this version: rbp was previously used in the vector loop without
# ever being initialized (undefined caller value -> runaway loop -> SIGSEGV),
# and also held the scalar limit (n-2) instead of the vector limit (n-5),
# letting the vector loop write past column n-2. Now the vector limit is set
# explicitly before the vector loop and the scalar limit before the scalar
# loop, both computed fresh each row.
#
# Strategy: each tstep runs two identical passes (A->B, then B->A), selected
# by a toggle. Passes iterate over rows; inner loop over columns is done in
# chunks of 4 doubles with AVX (rolling center/left/right registers), with a
# scalar cleanup for the remaining <= 3 columns.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Register map (callee-saved regs pushed):
#   rdi = n-1 (exclusive row-loop bound, computed once)
#   rsi = n
#   rdx = A (original), rcx = B (original)
#   rbx = pass toggle (0: A->B, 1: B->A)
#   rbp = inner-loop limit (n-5 for vector phase, n-2 for scalar phase,
#         recomputed at each phase entry)
#   r8  = src row i-1 (up)
#   r9  = src row i   (center)
#   r10 = src row i+1 (down)
#   r11 = dst row i
#   r12 = src base, r13 = dst base
#   r14 = remaining passes (2*tsteps)
#   r15 = row index i
#   rax = column index j
#   ymm15 = 0.2 broadcast (4 doubles)
#   ymm4/ymm5/ymm6 = left/center/right rolling vectors
#   ymm7/ymm8 = up/down loads, xmm0 = scalar scratch

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # keep 16-byte alignment

    mov     %rdi, %r14              # r14 = tsteps
    add     %r14, %r14              # r14 = 2*tsteps passes total
    lea     -1(%rsi), %rdi          # rdi = n-1 (loop while i < n-1, i.e. i <= n-2)
    xor     %ebx, %ebx              # toggle = 0
    vmovupd .Lconst_02(%rip), %ymm15  # broadcast 0.2

.Lpass_loop:
    test    %ebx, %ebx
    jne     .Lsrc_B
    mov     %rdx, %r12              # pass even: src = A
    mov     %rcx, %r13              #             dst = B
    jmp     .Lpass_start
.Lsrc_B:
    mov     %rcx, %r12              # pass odd: src = B
    mov     %rdx, %r13              #           dst = A

.Lpass_start:
    # Row pointers for i = 1: up = src+0, mid = src+n, down = src+2n,
    # dst row = dst + n.
    mov     %r12, %r8               # up   = row 0
    lea     (%r8,%rsi,8), %r9       # mid  = row 1
    lea     (%r9,%rsi,8), %r10      # down = row 2
    lea     (%r13,%rsi,8), %r11     # dst  = row 1
    mov     $1, %r15                # i = 1

.Lrow_loop:
    cmp     %rdi, %r15              # i >= n-1 ?
    jge     .Lpass_end

    mov     $1, %rax                # j = 1
    cmp     $6, %rsi                # n >= 6 ? (at least one full 4-lane vector)
    jl      .Lscalar

    # Vector init (j = 1): left = mid[0..3], center = mid[1..4]
    vmovupd (%r9), %ymm4            # left
    vmovupd 8(%r9), %ymm5           # center
    lea     -5(%rsi), %rbp          # rbp = n-5 (vector limit: j <= n-5)

.Lvec_loop:
    # right = mid[j+1 .. j+4]; up/down = src[i-1][j..j+3], src[i+1][j..j+3]
    vmovupd 8(%r9,%rax,8), %ymm6    # right
    vmovupd (%r8,%rax,8), %ymm7     # up
    vmovupd (%r10,%rax,8), %ymm8    # down
    vaddpd  %ymm6, %ymm5, %ymm0     # center + right
    vaddpd  %ymm4, %ymm0, %ymm0     # + left
    vaddpd  %ymm7, %ymm0, %ymm0     # + up
    vaddpd  %ymm8, %ymm0, %ymm0     # + down
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%r11,%rax,8)    # dst[i][j..j+3]

    # Roll registers for j += 4: new left = old center, new center = old right
    vmovapd %ymm5, %ymm4
    vmovapd %ymm6, %ymm5
    add     $4, %rax
    cmp     %rbp, %rax              # continue while j <= n-5 (then j+3 <= n-2)
    jle     .Lvec_loop

.Lscalar:
    # Handle remaining columns j = rax .. n-2 (also covers n < 6 entirely,
    # with rax == 1 from the row-loop prologue).
    lea     -2(%rsi), %rbp          # rbp = n-2 (inclusive scalar limit)
.Lsc_loop:
    cmp     %rbp, %rax
    jg      .Lrow_end
    vmovsd  (%r9,%rax,8), %xmm0              # center
    vaddsd  -8(%r9,%rax,8), %xmm0, %xmm0     # + left
    vaddsd  8(%r9,%rax,8), %xmm0, %xmm0      # + right
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0       # + up
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0      # + down
    vmulsd  %xmm15, %xmm0, %xmm0             # * 0.2
    vmovsd  %xmm0, (%r11,%rax,8)             # dst[i][j]
    inc     %rax
    jmp     .Lsc_loop

.Lrow_end:
    # Advance row pointers one row: new up = old mid, new mid = old down,
    # new down = old down + n, dst row += n.
    mov     %r9, %r8
    mov     %r10, %r9
    lea     (%r10,%rsi,8), %r10
    lea     (%r11,%rsi,8), %r11
    inc     %r15
    jmp     .Lrow_loop

.Lpass_end:
    xor     $1, %ebx                # swap direction for next pass
    dec     %r14
    jne     .Lpass_loop

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  32
.Lconst_02:
    .double 0.2, 0.2, 0.2, 0.2
