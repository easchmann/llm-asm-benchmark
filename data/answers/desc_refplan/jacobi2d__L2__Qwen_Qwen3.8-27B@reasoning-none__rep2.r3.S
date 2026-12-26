.text
.globl jacobi2d

.section .rodata
.align 8
.Lzero_point_two:
    .quad 0x3FC999999999999A

.text

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps
    leaq (%rdi, %rdi), %rdi

    # Load 0.2 into ymm15
    vmovsd .Lzero_point_two(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # rbx = 8 * n (bytes per row)
    movq %rsi, %rax
    imulq $8, %rax, %rax
    movq %rax, %rbx

    # r14 = n - 2
    leaq -2(%rsi), %r14

.Lhalf_step_loop:
    cmpq $0, %rdi
    jle .Ldone

    # Set up row pointers for row 1
    # Source row 1: A + 8*n
    # Source row 0: A
    # Source row 2: A + 16*n
    # Dest row 1: B + 8*n
    leaq (%rdx, %rbx), %r10       # source row i (i=1)
    movq %rdx, %r11               # source row i-1 (i=0)
    leaq (%rdx, %rbx, 2), %r15    # source row i+1 (i=2)
    leaq (%rcx, %rbx), %r13       # dest row i (i=1)

    movl $1, %r8d                  # i = 1

.Lrow_loop:
    cmpl %r14d, %r8d
    ja .Lrow_done

    # For this row, process vector part then scalar part
    # Vector part: j from 1 to vec_end - 1, step 4
    # vec_end = 1 + ((n - 2) & -4)
    
    # Compute vec_end once
    leal -2(%rsi), %eax
    andl $-4, %eax
    leal 1(%eax), %eax
    movl %eax, %ecx               # ecx = vec_end

    movl $1, %r9d                  # j = 1

.Lvec_loop:
    cmpl %ecx, %r9d
    jae .Lscalar_part

    imull $8, %r9d, %eax          # byte offset = j * 8

    # Load center, left, right, up, down
    vmovupd (%r10, %rax), %ymm0
    vaddpd -8(%r10, %rax), %ymm0, %ymm0
    vaddpd 8(%r10, %rax), %ymm0, %ymm0
    vaddpd (%r11, %rax), %ymm0, %ymm0
    vaddpd (%r15, %rax), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13, %rax)

    addl $4, %r9d
    jmp .Lvec_loop

.Lscalar_part:
    # Scalar part: j from r9d to n-2, step 1
.Lscalar_loop:
    cmpl %r14d, %r9d
    ja .Lrow_advance

    imull $8, %r9d, %eax          # byte offset = j * 8

    movsd (%r10, %rax), %xmm0
    addsd -8(%r10, %rax), %xmm0
    addsd 8(%r10, %rax), %xmm0
    addsd (%r11, %rax), %xmm0
    addsd (%r15, %rax), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r13, %rax)

    incl %r9d
    jmp .Lscalar_loop

.Lrow_advance:
    addq %rbx, %r10
    addq %rbx, %r11
    addq %rbx, %r15
    addq %rbx, %r13
    incl %r8d
    jmp .Lrow_loop

.Lrow_done:
    xchgq %rdx, %rcx
    decl %rdi
    jmp .Lhalf_step_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
