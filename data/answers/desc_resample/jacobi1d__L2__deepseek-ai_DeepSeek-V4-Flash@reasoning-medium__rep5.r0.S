    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          # tsteps loop counter
    movq %rsi, %r15          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    leaq -2(%r15), %r8       # interior = n - 2
    leaq -5(%r15), %r10      # vector limit = n - 5 = interior - 3

    # Load 1/3 constant broadcast into ymm0
    leaq .Lc_third(%rip), %rax
    vbroadcastsd (%rax), %ymm0

.Louter:
    # ---------- Step 1: update B from A ----------
    movl $1, %r9d            # i = 1
    cmpq %r10, %r9
    jg  .Lb_scalar

.Lb_loop:
    leaq (%r12,%r9,8), %rax  # &A[i]
    vmovupd -8(%rax), %ymm1  # A[i-1 .. i+2]
    vmovupd (%rax), %ymm2    # A[i   .. i+3]
    vmovupd 8(%rax), %ymm3   # A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm5
    vmulpd %ymm0, %ymm5, %ymm6
    leaq (%r13,%r9,8), %rbx  # &B[i]
    vmovupd %ymm6, (%rbx)

    addq $4, %r9
    cmpq %r10, %r9
    jle .Lb_loop

.Lb_scalar:
    cmpq %r8, %r9
    jg  .Lb_done
.Lb_scalar_loop:
    leaq (%r12,%r9,8), %rax
    movsd -8(%rax), %xmm1
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    leaq .Lc_third(%rip), %rdi
    vmulsd (%rdi), %xmm1, %xmm1
    leaq (%r13,%r9,8), %rbx
    movsd %xmm1, (%rbx)
    incq %r9
    cmpq %r8, %r9
    jle .Lb_scalar_loop
.Lb_done:

    # ---------- Step 2: update A from B ----------
    movl $1, %r9d
    cmpq %r10, %r9
    jg  .La_scalar

.La_loop:
    leaq (%r13,%r9,8), %rax  # &B[i]
    vmovupd -8(%rax), %ymm1
    vmovupd (%rax), %ymm2
    vmovupd 8(%rax), %ymm3
    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm5
    vmulpd %ymm0, %ymm5, %ymm6
    leaq (%r12,%r9,8), %rbx  # &A[i]
    vmovupd %ymm6, (%rbx)

    addq $4, %r9
    cmpq %r10, %r9
    jle .La_loop

.La_scalar:
    cmpq %r8, %r9
    jg  .La_done
.La_scalar_loop:
    leaq (%r13,%r9,8), %rax
    movsd -8(%rax), %xmm1
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    leaq .Lc_third(%rip), %rdi
    vmulsd (%rdi), %xmm1, %xmm1
    leaq (%r12,%r9,8), %rbx
    movsd %xmm1, (%rbx)
    incq %r9
    cmpq %r8, %r9
    jle .La_scalar_loop
.La_done:

    decq %r14
    jnz .Louter

.Ldone:
    vzeroupper               # clear upper SSE state
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.Lc_third:
    .double 0.3333333333333333

.section .note.GNU-stack,"",@progbits
