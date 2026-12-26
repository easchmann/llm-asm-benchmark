# jacobi2d - 5-point Jacobi stencil, 2D, double precision
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit YMM). No AVX-512. No function calls.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# Register plan:
#   rbp = rowBytes = 8*n            (row stride in bytes)
#   r10 = -rowBytes                 (for accessing the row above)
#   r14 = m = n-2                   (number of interior rows/cols)
#   r15 = nv = m >> 2               (full 4-wide vectors per row)
#   r11 = tail = m & 3              (scalar leftovers per row, constant)
#   rdi = tsteps                    (time-step loop counter)
#   r12 = source matrix base        (swapped with r13 between passes)
#   r13 = destination matrix base
#   rax, rdx = &src[i][j], &dst[i][j] cursors
#   r9  = row counter, rcx = vector counter, rbx = scalar counter,
#   r8  = pass counter
#   ymm5 = broadcast 0.2
jacobi2d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov    %rdx, %r12               # r12 = source base (A initially)
    mov    %rcx, %r13               # r13 = destination base (B initially)

    mov    %rsi, %rbp
    shl    $3, %rbp                 # rbp = rowBytes = 8*n
    mov    %rbp, %r10
    neg    %r10                     # r10 = -rowBytes

    lea    -2(%rsi), %r14           # r14 = m = n - 2
    test   %r14, %r14
    jle    .Ldone                   # m <= 0: no interior, nothing to do

    mov    %r14, %r15
    shr    $2, %r15                 # r15 = nv = floor(m/4)
    mov    %r14, %r11
    and    $3, %r11                 # r11 = tail = m & 3

    vbroadcastsd .Lpoint2(%rip), %ymm5   # ymm5 = 0.2 in all lanes

    test   %rdi, %rdi
    jle    .Ldone                   # guard tsteps <= 0 (robustness only)

.Ltime:
    mov    $2, %r8                  # two passes per time step
.Lpass:
    lea    8(%r12,%rbp), %rax       # rax = &src[1][1]
    lea    8(%r13,%rbp), %rdx       # rdx = &dst[1][1]
    mov    %r14, %r9                # r9 = m interior rows

.Lrow:
    # ---- vector part: floor(m/4) iterations of 4 elements ----
    mov    %r15, %rcx
    test   %rcx, %rcx
    jz     .Ltail
.Lvec:
    vmovupd (%rax), %ymm0           # center: src[i][j..j+3]
    vmovupd -8(%rax), %ymm1         # left
    vmovupd 8(%rax), %ymm2          # right
    vmovupd (%rax,%r10), %ymm3      # up (row above = -rowBytes)
    vmovupd (%rax,%rbp), %ymm4      # down (row below = +rowBytes)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0     # * 0.2
    vmovupd %ymm0, (%rdx)
    add    $32, %rax
    add    $32, %rdx
    dec    %rcx
    jnz    .Lvec

.Ltail:
    # ---- scalar part: m & 3 leftover elements ----
    mov    %r11, %rbx
    test   %rbx, %rbx
    jz     .Lrowend
.Lscal:
    vmovsd (%rax), %xmm0            # center
    vaddsd -8(%rax), %xmm0, %xmm0   # left
    vaddsd 8(%rax), %xmm0, %xmm0    # right
    vaddsd (%rax,%r10), %xmm0, %xmm0    # up
    vaddsd (%rax,%rbp), %xmm0, %xmm0    # down
    vmulsd %xmm5, %xmm0, %xmm0      # * 0.2
    vmovsd %xmm0, (%rdx)
    add    $8, %rax
    add    $8, %rdx
    dec    %rbx
    jnz    .Lscal

.Lrowend:
    # cursors point at element (i, n-1); the next row's first interior
    # element (i+1, 1) is 8 (border col n-1) + 8 (border col 0) = 16 bytes later
    add    $16, %rax
    add    $16, %rdx
    dec    %r9
    jnz    .Lrow

    # swap source and destination for the second pass
    # (after 2 passes the roles return to A-source/B-dest for the next step)
    xchg   %r12, %r13
    dec    %r8
    jnz    .Lpass

    dec    %rdi
    jnz    .Ltime

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.Lend:
    .size jacobi2d, .Lend - jacobi2d

    .section .rodata
    .align 32
.Lpoint2:
    .double 0.2
