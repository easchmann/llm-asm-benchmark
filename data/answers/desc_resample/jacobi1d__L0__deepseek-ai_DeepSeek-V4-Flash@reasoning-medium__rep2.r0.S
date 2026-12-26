.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12          # r12 = tsteps
    movq %rsi, %rbx          # rbx = n
    movq %rdx, %r13          # r13 = A
    movq %rcx, %r14          # r14 = B

    leaq -2(%rbx), %r8       # r8 = m = n-2 (number of interior elements)

    movapd .LC1(%rip), %xmm0 # xmm0 = [1/3, 1/3]

    xorl %r11d, %r11d        # t = 0
.Ltloop:
    cmpq %r12, %r11
    jae .Lend_tloop

    # First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %r10            # i = 1
.Lvloop1:
    cmpq %r8, %r10
    jge .Lvloop1end
    # compute B[i], B[i+1]
    leaq -1(%r10), %rax
    movupd (%r13,%rax,8), %xmm1   # [A[i-1], A[i]]
    movupd (%r13,%r10,8), %xmm2   # [A[i], A[i+1]]
    leaq 1(%r10), %rax
    movupd (%r13,%rax,8), %xmm3   # [A[i+1], A[i+2]]
    addpd %xmm2, %xmm1
    addpd %xmm3, %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%r14,%r10,8)   # store B[i], B[i+1]
    addq $2, %r10
    jmp .Lvloop1
.Lvloop1end:
.Ssloop1:
    cmpq %r8, %r10
    jg .Ssloop1end
    # scalar compute B[i]
    leaq -1(%r10), %rax
    movsd (%r13,%rax,8), %xmm1
    movsd (%r13,%r10,8), %xmm2
    leaq 1(%r10), %rax
    movsd (%r13,%rax,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%r10,8)
    incq %r10
    jmp .Ssloop1
.Ssloop1end:

    # Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %r10            # i = 1
.Lvloop2:
    cmpq %r8, %r10
    jge .Lvloop2end
    leaq -1(%r10), %rax
    movupd (%r14,%rax,8), %xmm1   # [B[i-1], B[i]]
    movupd (%r14,%r10,8), %xmm2   # [B[i], B[i+1]]
    leaq 1(%r10), %rax
    movupd (%r14,%rax,8), %xmm3   # [B[i+1], B[i+2]]
    addpd %xmm2, %xmm1
    addpd %xmm3, %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%r13,%r10,8)   # store A[i], A[i+1]
    addq $2, %r10
    jmp .Lvloop2
.Lvloop2end:
.Ssloop2:
    cmpq %r8, %r10
    jg .Ssloop2end
    leaq -1(%r10), %rax
    movsd (%r14,%rax,8), %xmm1
    movsd (%r14,%r10,8), %xmm2
    leaq 1(%r10), %rax
    movsd (%r14,%rax,8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp .Ssloop2
.Ssloop2end:

    incq %r11
    jmp .Ltloop
.Lend_tloop:

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size jacobi1d, .-jacobi1d

.section .rodata
.align 16
.LC1:
    .double 0.33333333333333331
    .double 0.33333333333333331
