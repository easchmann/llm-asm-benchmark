.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.p2align 4
jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Precompute constants
    movq    %r13, %rax
    subq    $2, %rax            # interior_count = n-2
    movq    %rax, %rbp          # rbp = interior_count

    # row stride = n * 8 bytes
    leaq    (,%r13,8), %r13     # r13 = n*8

    # Set up constant 0.2
    leaq    .LC0(%rip), %rax
    vbroadcastsd (%rax), %ymm0

    # Main loop over tsteps
    movq    %r12, %r12          # tsteps
.Lstep_loop:
    # =========== PASS 1: A → B ===========
    # initialize row pointers
    movq    %r14, %r8           # prev = A
    movq    %r14, %r9
    addq    %r13, %r9           # curr = A + n
    movq    %r9, %r10
    addq    %r13, %r10          # next = A + 2n
    movq    %r15, %r11
    addq    %r13, %r11          # out = B + n

    movq    %rbp, %rbx          # row counter = interior_count
.Lrow_loop1:
    # process one row
    # vector loop
    movq    $1, %rdi            # j = 1 (element index)
    cmpq    $4, %rbp
    jl      .Lscalar_tail1

.Lvec_loop1:
    movq    %rbp, %rax
    subq    $5, %rax            # need j <= n-5
    cmpq    %rax, %rdi
    jg      .Lscalar_tail1

    # offset = j*8
    movq    %rdi, %rax
    shlq    $3, %rax

    vmovupd (%r9,%rax), %ymm1       # curr[j..j+3]
    vmovupd -8(%r9,%rax), %ymm2     # curr[j-1..j+2]
    vmovupd 8(%r9,%rax), %ymm3      # curr[j+1..j+4]
    vmovupd (%r8,%rax), %ymm4       # prev[j..j+3]
    vmovupd (%r10,%rax), %ymm5      # next[j..j+3]

    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11,%rax)

    addq    $4, %rdi
    jmp     .Lvec_loop1

.Lscalar_tail1:
    # scalar loop for remaining j
    cmpq    %rbp, %rdi
    jg      .Lrow_done1
.Lscalar_loop1:
    movq    %rdi, %rax
    shlq    $3, %rax
    movsd   (%r9,%rax), %xmm1
    movsd   -8(%r9,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%r9,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r8,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r10,%rax), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax)
    incq    %rdi
    cmpq    %rbp, %rdi
    jle     .Lscalar_loop1

.Lrow_done1:
    # advance pointers
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %r10
    addq    %r13, %r11
    decq    %rbx
    jnz     .Lrow_loop1

    # =========== PASS 2: B → A ===========
    movq    %r15, %r8           # prev = B
    movq    %r15, %r9
    addq    %r13, %r9           # curr = B + n
    movq    %r9, %r10
    addq    %r13, %r10          # next = B + 2n
    movq    %r14, %r11
    addq    %r13, %r11          # out = A + n

    movq    %rbp, %rbx
.Lrow_loop2:
    movq    $1, %rdi
    cmpq    $4, %rbp
    jl      .Lscalar_tail2

.Lvec_loop2:
    movq    %rbp, %rax
    subq    $5, %rax
    cmpq    %rax, %rdi
    jg      .Lscalar_tail2

    movq    %rdi, %rax
    shlq    $3, %rax

    vmovupd (%r9,%rax), %ymm1
    vmovupd -8(%r9,%rax), %ymm2
    vmovupd 8(%r9,%rax), %ymm3
    vmovupd (%r8,%rax), %ymm4
    vmovupd (%r10,%rax), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11,%rax)

    addq    $4, %rdi
    jmp     .Lvec_loop2

.Lscalar_tail2:
    cmpq    %rbp, %rdi
    jg      .Lrow_done2
.Lscalar_loop2:
    movq    %rdi, %rax
    shlq    $3, %rax
    movsd   (%r9,%rax), %xmm1
    movsd   -8(%r9,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%r9,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r8,%rax), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r10,%rax), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax)
    incq    %rdi
    cmpq    %rbp, %rdi
    jle     .Lscalar_loop2

.Lrow_done2:
    addq    %r13, %r8
    addq    %r13, %r9
    addq    %r13, %r10
    addq    %r13, %r11
    decq    %rbx
    jnz     .Lrow_loop2

    # decrement tsteps
    decq    %r12
    jnz     .Lstep_loop

.Lend:
    # restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.LC0:
    .double 0.2
