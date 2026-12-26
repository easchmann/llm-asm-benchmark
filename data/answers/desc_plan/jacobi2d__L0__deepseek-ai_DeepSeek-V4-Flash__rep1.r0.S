.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# args: rdi=tsteps, rsi=n, rdx=A, rcx=B
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save n and tsteps
    movq %rsi, %rbx          # rbx = n
    movq %rdi, %r13          # r13 = tsteps
    movq %rdx, %r14          # r14 = A base
    movq %rcx, %r15          # r15 = B base

    # Row stride in bytes = n*8
    leaq (%rbx,%rbx,8), %r12 # placeholder, will overwrite after
    movq %rbx, %rax
    shlq $3, %rax            # rax = n*8
    movq %rax, %r12          # r12 = row stride

    # tsteps loop
    xorq %rbp, %rbp          # t = 0
.Ltloop:
    cmpq %r13, %rbp
    jge .Ldone

    # First pass: A -> B
    # i from 1 to n-2
    movq $1, %r8             # r8 = i
.Li_ab:
    movq %rbx, %rax
    subq $2, %rax            # n-2
    cmpq %rax, %r8
    jg .Li_ab_end

    # compute row pointers for A
    movq %r8, %rcx
    imulq %r12, %rcx         # i*stride
    movq %r14, %rdx
    addq %rcx, %rdx          # A_curr = A + i*stride

    movq %rdx, %rsi
    subq %r12, %rsi          # A_above = A_curr - stride

    movq %rdx, %rdi
    addq %r12, %rdi          # A_below = A_curr + stride

    # B_curr = B + i*stride
    movq %r15, %r9
    addq %rcx, %r9

    # j from 1 to n-2
    movq $1, %r10            # j = 1
.Lj_ab:
    movq %rbx, %rax
    subq $2, %rax            # n-2
    cmpq %rax, %r10
    jg .Lj_ab_end

    # vector loop: process 4 doubles per iteration
    movq %r10, %r11          # r11 = j
    movq %rbx, %rax
    subq $2, %rax            # n-2
    movq %rax, %rcx
    subq %r11, %rcx          # elements remaining
    cmpq $4, %rcx
    jl .Ltail_ab             # if (n-2 - j) < 4, scalar tail

.Lvec_ab:
    # compute offsets in bytes
    movq %r11, %rax
    shlq $3, %rax            # rax = j*8

    # Load A[j-1]
    movq -8(%rdx,%rax), %ymm1
    # Load A[j]
    vmovupd (%rdx,%rax), %ymm2
    # Load A[j+1]
    vmovupd 8(%rdx,%rax), %ymm3
    # Load A_above[j]
    vmovupd (%rsi,%rax), %ymm4
    # Load A_below[j]
    vmovupd (%rdi,%rax), %ymm5

    vaddpd %ymm2, %ymm1, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm0, %ymm0

    # multiply by 0.2
    movq $0x3FC999999999999A, %rcx
    vmovq %rcx, %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd %ymm6, %ymm0, %ymm0

    # store to B
    vmovupd %ymm0, (%r9,%rax)

    addq $4, %r11
    movq %rbx, %rax
    subq $2, %rax
    movq %rax, %rcx
    subq %r11, %rcx
    cmpq $4, %rcx
    jge .Lvec_ab

.Ltail_ab:
    # scalar tail
.Ltail_loop_ab:
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jg .Lj_ab_end

    movq %r11, %rax
    shlq $3, %rax

    movsd -8(%rdx,%rax), %xmm0
    addsd (%rdx,%rax), %xmm0
    addsd 8(%rdx,%rax), %xmm0
    addsd (%rsi,%rax), %xmm0
    addsd (%rdi,%rax), %xmm0

    movq $0x3FC999999999999A, %rcx
    movq %rcx, %xmm1
    mulsd %xmm1, %xmm0

    movsd %xmm0, (%r9,%rax)

    incq %r11
    jmp .Ltail_loop_ab

.Lj_ab_end:
    incq %r8
    jmp .Li_ab

.Li_ab_end:

    # Second pass: B -> A
    # i from 1 to n-2
    movq $1, %r8
.Li_ba:
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jg .Li_ba_end

    movq %r8, %rcx
    imulq %r12, %rcx
    movq %r15, %rdx
    addq %rcx, %rdx          # B_curr

    movq %rdx, %rsi
    subq %r12, %rsi          # B_above

    movq %rdx, %rdi
    addq %r12, %rdi          # B_below

    movq %r14, %r9
    addq %rcx, %r9           # A_curr

    movq $1, %r10
.Lj_ba:
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r10
    jg .Lj_ba_end

    movq %r10, %r11
    movq %rbx, %rax
    subq $2, %rax
    movq %rax, %rcx
    subq %r11, %rcx
    cmpq $4, %rcx
    jl .Ltail_ba

.Lvec_ba:
    movq %r11, %rax
    shlq $3, %rax

    vmovupd -8(%rdx,%rax), %ymm1
    vmovupd (%rdx,%rax), %ymm2
    vmovupd 8(%rdx,%rax), %ymm3
    vmovupd (%rsi,%rax), %ymm4
    vmovupd (%rdi,%rax), %ymm5

    vaddpd %ymm2, %ymm1, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm0, %ymm0

    movq $0x3FC999999999999A, %rcx
    vmovq %rcx, %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%r9,%rax)

    addq $4, %r11
    movq %rbx, %rax
    subq $2, %rax
    movq %rax, %rcx
    subq %r11, %rcx
    cmpq $4, %rcx
    jge .Lvec_ba

.Ltail_ba:
.Ltail_loop_ba:
    movq %rbx, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jg .Lj_ba_end

    movq %r11, %rax
    shlq $3, %rax

    movsd -8(%rdx,%rax), %xmm0
    addsd (%rdx,%rax), %xmm0
    addsd 8(%rdx,%rax), %xmm0
    addsd (%rsi,%rax), %xmm0
    addsd (%rdi,%rax), %xmm0

    movq $0x3FC999999999999A, %rcx
    movq %rcx, %xmm1
    mulsd %xmm1, %xmm0

    movsd %xmm0, (%r9,%rax)

    incq %r11
    jmp .Ltail_loop_ba

.Lj_ba_end:
    incq %r8
    jmp .Li_ba

.Li_ba_end:

    incq %rbp
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
