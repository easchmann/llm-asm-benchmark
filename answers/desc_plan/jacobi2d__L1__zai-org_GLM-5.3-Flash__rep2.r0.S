# jacobi2d - Jacobi 2D stencil, 5-point, two sweeps per time step.
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .section .rodata
    .align 32
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .align 16
jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rsi, %rbx
    shl $3, %rbx            # rbx = 8*n = row stride in bytes
    lea -2(%rsi), %r13      # r13 = m = n-2 = interior size
    mov %rdi, %r12          # r12 = time-step counter
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B

    cmp $1, %r13            # m must be >= 1 (n >= 3); degenerate guard
    jl .Ldone
    test %r12, %r12
    jz .Ldone

    vbroadcastsd .Lc02(%rip), %ymm5   # ymm5/xmm5 = 0.2 in all lanes

# ------------------------------------------------------------------
# SWEEP: one full stencil pass. Source matrix in r14, destination in
# r15. Reads interior elements of source rows i-1, i, i+1 (columns
# j-1..j+1), writes destination interior (i, j). Source is never
# written, destination is never read, A and B do not overlap.
# ------------------------------------------------------------------
.macro SWEEP
    # per-sweep pointer initialization (row i=1, column j=1 position)
    mov %r14, %r8
    add %rbx, %r8
    add $8, %r8             # r8 = source center row (i=1), col 1
    mov %r8, %r9
    sub %rbx, %r9           # r9 = source up row (i=0), col 1
    mov %r8, %r10
    add %rbx, %r10          # r10 = source down row (i=2), col 1
    mov %r15, %r11
    add %rbx, %r11
    add $8, %r11            # r11 = destination row (i=1), col 1

    mov %r13, %rbp          # rbp = number of interior rows
.Lrow\@:
    # split interior width m into 4-wide AVX body and scalar tail
    mov %r13, %rcx
    mov %r13, %rdx
    shr $2, %rcx            # rcx = m >> 2 body iterations
    and $3, %rdx            # rdx = m & 3 tail elements

    test %rcx, %rcx
    jz .Ltail\@

.Lbody\@:
    vmovupd (%r8), %ymm0    # center
    vmovupd -8(%r8), %ymm1  # left
    vmovupd 8(%r8), %ymm2   # right
    vmovupd (%r9), %ymm3    # up
    vmovupd (%r10), %ymm4   # down
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add $32, %r8
    add $32, %r9
    add $32, %r10
    add $32, %r11
    dec %rcx
    jnz .Lbody\@

.Ltail\@:
    test %rdx, %rdx
    jz .Lrowend\@
.Ltloop\@:
    vmovsd (%r8), %xmm0     # center
    vmovsd -8(%r8), %xmm1   # left
    vmovsd 8(%r8), %xmm2    # right
    vmovsd (%r9), %xmm3     # up
    vmovsd (%r10), %xmm4    # down
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)
    add $8, %r8
    add $8, %r9
    add $8, %r10
    add $8, %r11
    dec %rdx
    jnz .Ltloop\@

.Lrowend\@:
    # each pointer advanced 8*m bytes total this row and now sits at
    # column n-1 of its row; +16 bytes (8*n - 8*m) skips that boundary
    # column and the next row's column 0, landing on column 1.
    add $16, %r8
    add $16, %r9
    add $16, %r10
    add $16, %r11
    dec %rbp
    jnz .Lrow\@
.endm

.Ltstep:
    SWEEP                   # sweep 1: read A (r14), write B (r15)
    xchg %r14, %r15
    SWEEP                   # sweep 2: read B, write A
    xchg %r14, %r15
    dec %r12
    jnz .Ltstep

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d
