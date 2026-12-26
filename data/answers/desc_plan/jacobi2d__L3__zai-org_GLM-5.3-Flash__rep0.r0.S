    .text
    .p2align 4
    .globl jacobi2d
    .type  jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64, GNU assembler (AT&T syntax).
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register usage:
 *   rbx = source array base (A or B)
 *   r12 = destination array base (B or A)
 *   r14 = row stride in bytes (8*n)
 *   rsi = negative row stride (-8*n), used as scaled index for "up" loads
 *   rbp = n-2 (number of interior rows / interior elements per row)
 *   r15 = half-sweep counter (2 per time step)
 *   rdi = time-step counter
 *   r8  = advancing source row pointer (points at first interior element)
 *   r9  = advancing destination row pointer (same position)
 *   r10 = interior-row counter
 *   r11 = vector-group counter / scalar-tail counter
 *   ymm0 = vector constant 0.2 (never clobbered)
 *   ymm1 = vector accumulator
 *   xmm2 = scalar constant 0.2 (low lane of ymm0)
 *   xmm1 = scalar accumulator in the tail loop
 *
 * Per time step: two half-sweeps swapping src/dst base pointers with xchg.
 * Each half-sweep updates all interior elements j = 1..n-2, rows i = 1..n-2
 * with B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]).
 * Borders are never written.
 */
jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r14
    push %r15                      # 5 pushes: rsp stays 16-byte aligned

    mov  %rdx, %rbx                # rbx = A (initial source)
    mov  %rcx, %r12                # r12 = B (initial destination)
    mov  %rsi, %r14                # r14 = n
    lea  -2(%r14), %rbp            # rbp = n-2
    shl  $3, %r14                  # r14 = 8*n = row stride in bytes
    mov  %r14, %rsi                # rsi = stride
    neg  %rsi                      # rsi = -8*n (for "up" neighbour addressing)

    vmovapd .Lcst(%rip), %ymm0     # ymm0 = 0.2 broadcast (4 doubles)
    vmovapd %xmm0, %xmm2           # xmm2 = scalar 0.2 in low lane

.Ltime:
    mov  $2, %r15                  # two half-sweeps per time step
.Lhalf:
    # source/destination row pointers: row 1, then +8 so they point at column 1
    mov  %rbx, %r8
    add  %r14, %r8
    add  $8, %r8
    mov  %r12, %r9
    add  %r14, %r9
    add  $8, %r9
    mov  %rbp, %r10                # n-2 interior rows

.Lrow:
    # ---- vector main loop: groups of 4 interior columns ----
    mov  %rbp, %r11
    shr  $2, %r11                  # r11 = (n-2) >> 2 groups
    je   .Lts
.Lv:
    vmovupd (%r8), %ymm1           # center:  src[i][j .. j+3]
    vaddpd (%r8,%r14,1), %ymm1, %ymm1   # + down  (i+1, j)
    vaddpd (%r8,%rsi,1), %ymm1, %ymm1   # + up    (i-1, j)
    vaddpd -8(%r8), %ymm1, %ymm1        # + left  (j-1)
    vaddpd 8(%r8), %ymm1, %ymm1         # + right (j+1)
    vmulpd %ymm0, %ymm1, %ymm1     # * 0.2
    vmovupd %ymm1, (%r9)           # dst[i][j .. j+3]
    add  $32, %r8
    add  $32, %r9
    dec  %r11
    jne  .Lv

.Lts:
    # ---- scalar tail: remaining (n-2) & 3 columns, one at a time ----
    # r8/r9 already advanced past all vector groups by the loop above.
    mov  %rbp, %r11
    and  $3, %r11
    je   .Ltd
.Ls:
    vmovsd (%r8), %xmm1            # center
    vaddsd -8(%r8), %xmm1, %xmm1   # + left
    vaddsd 8(%r8), %xmm1, %xmm1    # + right
    vaddsd (%r8,%r14,1), %xmm1, %xmm1   # + down
    vaddsd (%r8,%rsi,1), %xmm1, %xmm1   # + up
    vmulsd %xmm2, %xmm1, %xmm1     # * 0.2
    vmovsd %xmm1, (%r9)            # store
    add  $8, %r8
    add  $8, %r9
    dec  %r11
    jne  .Ls
.Ltd:
    add  %r14, %r8                 # advance to next interior row
    add  %r14, %r9
    dec  %r10
    jne  .Lrow

    xchg %rbx, %r12                # swap roles: next half-sweep reads what
    dec  %r15                      # was just written
    jne  .Lhalf
    dec  %rdi
    jne  .Ltime

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size jacobi2d, . - jacobi2d

    .section .rodata
    .p2align 5                     # 32-byte aligned for vmovapd
.Lcst:
    .double 0.2, 0.2, 0.2, 0.2
