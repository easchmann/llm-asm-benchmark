    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13

    # Save original A and B pointers
    movq %rdx, %r12
    movq %rcx, %r13

    # rbx = n - 2  (number of interior points)
    movq %rsi, %rbx
    subq $2, %rbx
    jle .Lreturn           # if n <= 2, do nothing

    # Broadcast 1/3 into ymm8
    leaq .Lone_third(%rip), %rax
    vbroadcastsd (%rax), %ymm8

    # r10 = number of full vector iterations (interior count / 4)
    movq %rbx, %rax
    shrq $2, %rax          # rax = (n-2) / 4
    movq %rax, %r10

    # r11 = remainder count = (n-2) % 4
    movq %rbx, %r11
    andq $3, %r11

.Ltstep_loop:
    # ---------- Phase 1: B[1..n-2] from A ----------
    movq %r12, %rdx        # A base
    movq %r13, %rcx        # B base

    # Vector loop for i = 1 .. 1+4*(vec_count-1)
    xorq %rax, %rax        # loop counter = 0
.Lphase1_vec:
    cmpq %r10, %rax
    jge .Lphase1_scalar_start
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%rdx), %ymm0      # A[i-1 .. i+2]
    vmovupd (%rdx), %ymm1        # A[i   .. i+3]
    vmovupd 8(%rdx), %ymm2       # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm8, %ymm0, %ymm0   # multiply by 1/3
    vmovupd %ymm0, (%rcx)        # store to B[i..i+3]
    addq $32, %rdx
    addq $32, %rcx
    incq %rax
    jmp .Lphase1_vec

.Lphase1_scalar_start:
    # Scalar remainder for i = vec_count*4+1 .. n-2
    movq %r10, %rax
    shlq $2, %rax
    addq $1, %rax            # rax = first interior index for remainder
    movq %r12, %rdx
    movq %r13, %rcx
    leaq (%rdx,%rax,8), %rdx # A + i*8
    leaq (%rcx,%rax,8), %rcx # B + i*8

.Lphase1_scalar:
    cmpq %rbx, %rax
    jg .Lphase2_start
    movsd -8(%rdx), %xmm0
    addsd (%rdx), %xmm0
    addsd 8(%rdx), %xmm0
    mulsd .Lone_third(%rip), %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    incq %rax
    jmp .Lphase1_scalar

.Lphase2_start:
    # ---------- Phase 2: A[1..n-2] from B ----------
    movq %r13, %rdx        # B base
    movq %r12, %rcx        # A base

    # Vector loop
    xorq %rax, %rax
.Lphase2_vec:
    cmpq %r10, %rax
    jge .Lphase2_scalar_start
    vmovupd -8(%rdx), %ymm0      # B[i-1 .. i+2]
    vmovupd (%rdx), %ymm1        # B[i   .. i+3]
    vmovupd 8(%rdx), %ymm2       # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)        # store to A[i..i+3]
    addq $32, %rdx
    addq $32, %rcx
    incq %rax
    jmp .Lphase2_vec

.Lphase2_scalar_start:
    # Scalar remainder
    movq %r10, %rax
    shlq $2, %rax
    addq $1, %rax
    movq %r13, %rdx
    movq %r12, %rcx
    leaq (%rdx,%rax,8), %rdx
    leaq (%rcx,%rax,8), %rcx

.Lphase2_scalar:
    cmpq %rbx, %rax
    jg .Ltstep_done
    movsd -8(%rdx), %xmm0
    addsd (%rdx), %xmm0
    addsd 8(%rdx), %xmm0
    mulsd .Lone_third(%rip), %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    incq %rax
    jmp .Lphase2_scalar

.Ltstep_done:
    decq %rdi
    jnz .Ltstep_loop

.Lreturn:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333333333333333

    .text
.Lend:
    .size jacobi1d, .Lend - jacobi1d
