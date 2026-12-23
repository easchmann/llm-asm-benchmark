.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B

    # inner = n - 2
    leaq -2(%r13), %r8

    # load 1/3 constant broadcast to ymm7
    leaq .Lc0(%rip), %rax
    vbroadcastsd (%rax), %ymm7

    xorl %ebx, %ebx      # t = 0

.Ltloop:
    cmpq %r12, %rbx
    jge .Lend

    # ========= B loop =========
    movq $1, %r9         # i = 1
    cmpq $3, %r8
    jl .Lb_scalar
    leaq -3(%r8), %rcx   # max vector i = inner-3
    movq %r9, %rax

.Lb_vec:
    cmpq %rcx, %rax
    jg .Lb_vec_end
    # compute addresses
    movq %rax, %rdx      # i
    leaq -1(%rdx), %rsi  # i-1
    leaq (%r14,%rsi,8), %rdi
    vmovupd (%rdi), %ymm0
    leaq (%r14,%rdx,8), %rdi
    vmovupd (%rdi), %ymm1
    leaq 1(%rdx), %rsi   # i+1
    leaq (%r14,%rsi,8), %rdi
    vmovupd (%rdi), %ymm2

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm7, %ymm3, %ymm3

    leaq (%r15,%rdx,8), %rdi
    vmovupd %ymm3, (%rdi)

    addq $4, %rax
    jmp .Lb_vec
.Lb_vec_end:
    movq %rax, %r9

.Lb_scalar:
    cmpq %r8, %r9
    jg .Lb_done
.Lb_scalar_loop:
    leaq -1(%r9), %rax
    movsd (%r14,%rax,8), %xmm0
    movsd (%r14,%r9,8), %xmm1
    leaq 1(%r9), %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r15,%r9,8)
    addq $1, %r9
    cmpq %r8, %r9
    jle .Lb_scalar_loop
.Lb_done:

    # ========= A loop =========
    movq $1, %r9
    cmpq $3, %r8
    jl .La_scalar
    leaq -3(%r8), %rcx
    movq %r9, %rax

.La_vec:
    cmpq %rcx, %rax
    jg .La_vec_end
    movq %rax, %rdx
    leaq -1(%rdx), %rsi
    leaq (%r15,%rsi,8), %rdi
    vmovupd (%rdi), %ymm0
    leaq (%r15,%rdx,8), %rdi
    vmovupd (%rdi), %ymm1
    leaq 1(%rdx), %rsi
    leaq (%r15,%rsi,8), %rdi
    vmovupd (%rdi), %ymm2

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm7, %ymm3, %ymm3

    leaq (%r14,%rdx,8), %rdi
    vmovupd %ymm3, (%rdi)

    addq $4, %rax
    jmp .La_vec
.La_vec_end:
    movq %rax, %r9

.La_scalar:
    cmpq %r8, %r9
    jg .La_done
.La_scalar_loop:
    leaq -1(%r9), %rax
    movsd (%r15,%rax,8), %xmm0
    movsd (%r15,%r9,8), %xmm1
    leaq 1(%r9), %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r14,%r9,8)
    addq $1, %r9
    cmpq %r8, %r9
    jle .La_scalar_loop
.La_done:

    inc %rbx
    jmp .Ltloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lc0:
    .double 0.33333333333333333333
