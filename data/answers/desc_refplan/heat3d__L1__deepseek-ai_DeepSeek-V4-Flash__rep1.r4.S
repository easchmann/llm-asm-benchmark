    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
const_125:
    .double 0.125, 0.125, 0.125, 0.125

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute r15 = 8*n*n (plane stride)
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # rdi = 2*tsteps (number of half-steps)
    leaq (%rdi,%rdi), %rdi

    vbroadcastsd const_125(%rip), %ymm15

    # Register usage:
    # rdi: remaining half-steps
    # rsi: n
    # rdx: source array
    # rcx: dest array
    # r8: i
    # r9: j
    # r10: k
    # r11: vector loop end
    # r12: j-1 line pointer
    # r13: source line pointer
    # r14: dest line pointer
    # r15: 8*n*n
    # rbp: i+1 line pointer
    # rbx: i-1 line pointer

.Lhalf_step:
    # i from 1 to n-2
    movq $1, %r8
.Li_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Ldone_i

    # j from 1 to n-2
    movq $1, %r9
.Lj_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .Ldone_j

    # Compute base offset for (i,j,0)
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax

    # Set up source and dest pointers
    leaq (%rdx,%rax), %r13
    leaq (%rcx,%rax), %r14

    # i-1 and i+1 lines
    movq %r13, %rbx
    subq %r15, %rbx
    movq %r13, %rbp
    addq %r15, %rbp

    # Compute 8*n for j±1 offsets
    movq %rsi, %rax
    shlq $3, %rax

    # j-1 line
    movq %r13, %r12
    subq %rax, %r12

    # j+1: save j on stack, use r9 for j+1 pointer
    pushq %r9
    leaq (%r13,%rax), %r9   # r9 = j+1 pointer

    # Compute how many elements we can process with vector (multiple of 4, excluding boundary)
    # We need k from 1 to n-2, that's n-2 elements
    # Vector processes groups of 4: at most (n-3) & ~3 elements, but we need at least 4 for vector
    movq %rsi, %rax
    subq $2, %rax           # rax = n-2 (number of interior k)
    sarq $2, %rax           # rax = (n-2)/4
    leaq (%rax,%rax,4), %rax # rax = ((n-2)/4)*4 = largest multiple of 4 <= n-2
    testq %rax, %rax
    jz .Lno_vector          # if zero, use only scalar
    addq $1, %rax           # end = largest_4_multiple + 1, so k goes 1..largest_4_multiple
    movq %rax, %r11

    movq $1, %r10           # k
.Lk_vector:
    cmpq %r11, %r10
    jge .Ldone_vector

    # Load 4 doubles
    vmovupd (%r13,%r10,8), %ymm0    # center
    vmovupd (%rbp,%r10,8), %ymm1    # i+1
    vmovupd (%rbx,%r10,8), %ymm2    # i-1
    vmovupd (%r12,%r10,8), %ymm3    # j-1
    vmovupd (%r9,%r10,8), %ymm4     # j+1
    vmovupd 8(%r13,%r10,8), %ymm5   # k+1
    vmovupd -8(%r13,%r10,8), %ymm6  # k-1

    # d_i = (i+1) - 2*center + (i-1)
    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm0, %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    # d_j = (j+1) - 2*center + (j-1)
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm0, %ymm0, %ymm9
    vsubpd %ymm9, %ymm8, %ymm8

    # d_k = (k+1) - 2*center + (k-1)
    vaddpd %ymm6, %ymm5, %ymm9
    vaddpd %ymm0, %ymm0, %ymm10
    vsubpd %ymm10, %ymm9, %ymm9

    # total = d_i + d_j + d_k
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    # result = center + 0.125*total
    vmulpd %ymm15, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r14,%r10,8)

    addq $4, %r10
    jmp .Lk_vector

.Ldone_vector:
    jmp .Lscalar_entry

.Lno_vector:
    movq $1, %r10

.Lscalar_entry:
    # Scalar loop: k from r10 to n-2
    leaq -1(%rsi), %rax
    cmpq %rax, %r10
    jge .Ldone_k

.Lk_scalar:
    # Scalar version
    movsd (%r13,%r10,8), %xmm0
    movsd (%rbp,%r10,8), %xmm1
    movsd (%rbx,%r10,8), %xmm2
    movsd (%r12,%r10,8), %xmm3
    movsd (%r9,%r10,8), %xmm4
    movsd 8(%r13,%r10,8), %xmm5
    movsd -8(%r13,%r10,8), %xmm6

    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7

    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8

    movsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm0, %xmm10
    subsd %xmm10, %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm0, %xmm7

    movsd %xmm7, (%r14,%r10,8)

    incq %r10
    cmpq %rax, %r10
    jl .Lk_scalar

.Ldone_k:
    popq %r9
    incq %r9
    jmp .Lj_loop

.Ldone_j:
    incq %r8
    jmp .Li_loop

.Ldone_i:
    # Swap source and destination
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_step

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
