.globl jacobi2d
.section .rodata
.align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

.text
.type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %rbp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute 2*tsteps (half-steps)
    leaq (%rdi,%rdi), %r13          # r13 = 2*tsteps
    # rdx = source, rcx = dest
    movq %rdx, %r14                 # save A
    movq %rcx, %r15                 # save B

    # Load 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # vector length: vlen = 1 + ((n-2) & -4)   i.e., 1 + 4*floor((n-2)/4)
    movq %rsi, %rax
    subq $2, %rax                   # n-2
    andq $-4, %rax                  # (n-2) & ~3
    addq $1, %rax                   # +1 -> columns j=1 ... rax-1 are vector

    # Let's do tsteps times
.Lhalfstep_loop:
    testq %r13, %r13
    jz .Ldone

    # row counters: r8 = i (1..n-2), end condition i < n-1
    movq $1, %r8

    # row pointers: source row i, prev, next; dest row i
    # source base in rdx, dest in rcx
    leaq (%rdx,%rsi,8), %r10       # r10 = source row i (i=1)
    leaq (%rdx), %rbx             # rbx = source row i-1 (i=1 -> row 0)
    leaq (%rdx,%rsi,16), %r12     # r12 = source row i+1
    leaq (%rcx,%rsi,8), %r11      # r11 = dest row i

.Lrow_loop:
    cmpq %rsi, %r8
    jge .Lnext_halfstep            # if i >= n-1, done this half-step
    subq $1, %rsi                  # temporarily change? No, keep n in rsi; use cmp with n-1
    # Actually need to compare i < n-1, so compute n-1
    movq %rsi, %rbp
    subq $1, %rbp                 # rbp = n-1
    cmpq %rbp, %r8
    jge .Lskip_row

    # vector part: j=1..rax-1
    movq $1, %r9
.Lvec_loop:
    cmpq %rax, %r9
    jge .Lscalar_part

    # load centre, left, right, down, up into ymm0-ymm2
    movq %r10, %rdi
    movq %r9, %rsi
    shlq $3, %rsi                 # 8*j
    addq %rsi, %rdi               # addr = row_i + 8*j
    vmovupd (%rdi), %ymm0         # centre
    vmovupd -8(%rdi), %ymm1       # left
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdi), %ymm1        # right
    vaddpd %ymm1, %ymm0, %ymm0
    movq %r12, %rdi               # row i+1
    addq %rsi, %rdi
    vmovupd (%rdi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    movq %rbx, %rdi               # row i-1
    addq %rsi, %rdi
    vmovupd (%rdi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    # store to destination
    movq %r11, %rdi
    addq %rsi, %rdi
    vmovupd %ymm0, (%rdi)

    addq $4, %r9
    jmp .Lvec_loop

.Lscalar_part:
    cmpq %rsi, %r9          # compare with n (rsi unchanged)
    jge .Lrow_end

    # scalar loads and adds
    movq %r10, %rdi
    movq %r9, %rsi2
    shlq $3, %rsi2
    addq %rsi2, %rdi
    movsd (%rdi), %xmm0
    movsd -8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movq %r12, %rdi
    addq %rsi2, %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    movq %rbx, %rdi
    addq %rsi2, %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm0

    mulsd %xmm15, %xmm0

    movq %r11, %rdi
    addq %rsi2, %rdi
    movsd %xmm0, (%rdi)

    incq %r9
    jmp .Lscalar_part

.Lrow_end:
    # advance pointers by 8*n
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11
    incq %r8
    jmp .Lrow_loop

.Lskip_row:
    # swap source/dest
    movq %rdx, %rdi
    movq %rcx, %rdx
    movq %rdi, %rcx
    decl %r13
    jmp .Lhalfstep_loop

.Lnext_halfstep:
    # swap source/dest and continue
    movq %rdx, %rdi
    movq %rcx, %rdx
    movq %rdi, %rcx
    decl %r13
    jmp .Lhalfstep_loop

.Ldone:
    vzeroupper
    popq %rbp
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
