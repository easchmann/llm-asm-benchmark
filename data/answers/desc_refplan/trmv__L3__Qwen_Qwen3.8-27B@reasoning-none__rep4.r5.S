.text
.globl trmv
.type trmv, @function

trmv:
    # Arguments: rdi=n, rsi=L, rdx=x, rcx=y
    # Save callee-saved: rbx, r12-r15
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12     # r12 = n
    movq %rsi, %r13     # r13 = L (row pointer)
    movq %rdx, %r14     # r14 = x
    movq %rcx, %r15     # r15 = y

    # row_stride = 8*n
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %rbx     # rbx = 8*n

    xorl %eax, %eax     # i = 0 (rax = i)

    cmpq %r12, %rax
    jge .Ldone

.Louter:
    # rax = i
    movq %rax, %rcx     # rcx = i (save for later use)

    # num_valid = i + 1
    leaq 1(,%rax), %rdx # rdx = i + 1

    vxorpd %ymm0, %ymm0, %ymm0

    # Vector part: (i+1) & ~3
    movq %rdx, %r8
    andq $-4, %r8
    shrq $2, %r8        # r8 = num vec iterations
    testq %r8, %r8
    jz .Lscalar_start

    xorl %esi, %esi     # esi = byte offset

.Lvec:
    decq %r8
    jz .Lvec_end

    vmovupd 0(%r13, %rsi), %ymm1
    vmovupd 0(%r14, %rsi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    jmp .Lvec

.Lvec_end:
    # rsi = byte offset of vector part end
    # num_vec_elems = rsi/8 = (i+1)&~3
    movq %rsi, %r8
    shrq $3, %r8        # r8 = start index for scalar part

.Lscalar_start:
    # Reduce ymm0
    vshufpd $0x4, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Scalar: j from r8 to rcx (i)
    cmpq %rcx, %r8
    jg .Lstore_y

.Lscalar:
    movq %r8, %rax
    shlq $3, %rax       # byte offset = 8*j
    vmovsd (%r13, %rax), %xmm1
    vmulsd (%r14, %rax), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r8
    cmpq %rcx, %r8
    jle .Lscalar

.Lstore_y:
    # Store y[i]
    movq %rcx, %rax
    shlq $3, %rax
    movsd %xmm0, (%r15, %rax)

    # Advance row pointer
    addq %rbx, %r13

    incq %rcx           # i++ (using rcx as i now)
    cmpq %r12, %rcx
    jge .Ldone

    # Update rax = i for next iteration
    movq %rcx, %rax
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmv, .-trmv
