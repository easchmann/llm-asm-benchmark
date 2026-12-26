.globl trmm
.type trmm, @function

.section .text
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in callee-saved regs
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movsd %xmm0, %xmm8       # alpha copy for scalar use
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B

    # Strides in bytes
    movq %rbx, %r15
    shlq $3, %r15            # r15 = m*8
    movq %r12, %rax
    shlq $3, %rax            # rax = n*8
    pushq %rax               # save n*8 on stack

    # Prepare alpha broadcast
    vbroadcastsd %xmm0, %ymm0

    # Outer loop: i from m-1 downto 0
    leaq -1(%rbx), %r8       # i = m-1
.Louter:
    cmpq $0, %r8
    jl .Ldone

    # Middle: vectorized over 4 columns
    xorl %r9d, %r9d          # j = 0
.Lvector:
    leaq 4(%r9), %r11
    cmpq %r12, %r11
    jg .Lscalar

    # Base address of row i in B: B + i*n*8
    movq %r14, %rax
    movq %r8, %r10
    imulq %r12, %r10
    shlq $3, %r10
    addq %r10, %rax
    leaq (%rax,%r9,8), %rax
    vmovupd (%rax), %ymm2     # acc = B[i][j..j+3]

    # k = i+1
    leaq 1(%r8), %rdi
    cmpq %rbx, %rdi
    jae .Lvector_done

    # A_ptr = A + k*m*8 + i*8
    movq %rdi, %r10
    imulq %r15, %r10
    leaq (%r13,%r10), %r10
    leaq (%r10,%r8,8), %r10   # A + (k*m + i)*8

    # B_ptr = B + k*n*8 + j*8
    movq %r14, %r11
    movq %rdi, %rcx
    imulq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %r11
    leaq (%r11,%r9,8), %r11

    # Inner k loop
.Linner_vec:
    vbroadcastsd (%r10), %ymm3
    vmovupd (%r11), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2

    addq %r15, %r10          # A_ptr += m*8
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r11          # B_ptr += n*8
    incq %rdi
    cmpq %rbx, %rdi
    jl .Linner_vec

.Lvector_done:
    vmulpd %ymm0, %ymm2, %ymm2
    movq %r14, %rax
    movq %r8, %r10
    imulq %r12, %r10
    shlq $3, %r10
    addq %r10, %rax
    leaq (%rax,%r9,8), %rax
    vmovupd %ymm2, (%rax)

    addq $4, %r9
    jmp .Lvector

.Lscalar:
    cmpq %r12, %r9
    jge .Lnext_i

    # Scalar accumulator: B[i][j]
    movq %r14, %rax
    movq %r8, %r10
    imulq %r12, %r10
    shlq $3, %r10
    addq %r10, %rax
    leaq (%rax,%r9,8), %rax
    movsd (%rax), %xmm2

    # k = i+1
    leaq 1(%r8), %rdi
    cmpq %rbx, %rdi
    jae .Lscalar_done

    # A_ptr = A + k*m*8 + i*8
    movq %rdi, %r10
    imulq %r15, %r10
    leaq (%r13,%r10), %r10
    leaq (%r10,%r8,8), %r10

    # B_ptr = B + k*n*8 + j*8
    movq %r14, %r11
    movq %rdi, %rcx
    imulq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %r11
    leaq (%r11,%r9,8), %r11

.Linner_scalar:
    movsd (%r10), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2

    addq %r15, %r10
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r11
    incq %rdi
    cmpq %rbx, %rdi
    jl .Linner_scalar

.Lscalar_done:
    mulsd %xmm8, %xmm2
    movq %r14, %rax
    movq %r8, %r10
    imulq %r12, %r10
    shlq $3, %r10
    addq %r10, %rax
    leaq (%rax,%r9,8), %rax
    movsd %xmm2, (%rax)

    incq %r9
    jmp .Lscalar

.Lnext_i:
    decq %r8
    jmp .Louter

.Ldone:
    popq %rax               # discard saved n*8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size trmm, .-trmm
