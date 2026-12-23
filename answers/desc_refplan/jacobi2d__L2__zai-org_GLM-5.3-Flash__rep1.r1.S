# void jacobi2d(long tsteps, long n, double *A, double *B)
# 5-point Jacobi stencil, two half-steps per iteration (B from A, then A from B).
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12
    push %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    addq %rdi, %rdi                 # 2 * tsteps half-steps
    vmovupd .LC0(%rip), %ymm15      # 0.2 in all lanes of ymm15

.Lhalf_loop:
    # Row pointers for i = 1:
    #   r10 = source row i, rbx = source row i-1, r12 = source row i+1,
    #   r11 = destination row i.  All advance by 8*n bytes per row.
    movq %rdx, %r10
    movq %rdx, %rbx
    movq %rcx, %r11
    leaq (%r10,%rsi,8), %r10        # source     + 8*n  (row 1)
    leaq (%r10,%rsi,8), %r12        # source     + 16*n (row 2)
    leaq (%r11,%rsi,8), %r11        # destination + 8*n  (row 1)

    # r13 = n-1: exclusive column limit for the scalar loop (j < n-1)
    leaq -1(%rsi), %r13
    # rax = 8 * (1 + ((n-2) & ~3)): exclusive byte-offset limit for the
    # vector loop; column j sits at byte offset 8*j inside a row.
    leaq -2(%rsi), %rax
    andq $-4, %rax
    incq %rax
    shlq $3, %rax

    leaq -2(%rsi), %r8              # number of interior rows (n - 2)

.Lrow_loop:
    # ---- vector part: j = 1, 5, 9, ... while 8*j < rax ----
    movq $8, %r9
    jmp .Lvec_check
.Lvec_loop:
    vmovupd (%r10,%r9), %ymm0       # centre
    vmovupd -8(%r10,%r9), %ymm1     # left   (j-1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9), %ymm1      # right  (j+1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9), %ymm1       # below  (i+1, j)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9), %ymm1       # above  (i-1, j)
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0     # * 0.2
    vmovupd %ymm0, (%r11,%r9)
    addq $32, %r9
.Lvec_check:
    cmpq %rax, %r9
    jb .Lvec_loop

    # ---- scalar part: remaining columns, j < n-1 ----
    movq %rax, %r9
    shrq $3, %r9                    # first scalar column = 1 + ((n-2) & ~3)
    jmp .Lscal_check
.Lscal_loop:
    vmovsd (%r10,%r9,8), %xmm0              # centre
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0     # left
    vaddsd 8(%r10,%r9,8), %xmm0, %xmm0      # right
    vaddsd (%r12,%r9,8), %xmm0, %xmm0       # below
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0       # above
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)
    incq %r9
.Lscal_check:
    cmpq %r13, %r9
    jb .Lscal_loop

    # advance all four row pointers by one row (8*n bytes)
    leaq (%r10,%rsi,8), %r10
    leaq (%r11,%rsi,8), %r11
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    decq %r8
    jnz .Lrow_loop

    # swap source and destination for the next half-step
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_loop

    pop %r13
    pop %r12
    pop %rbx
    vzeroupper
    ret
    .size jacobi2d, . - jacobi2d

    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
