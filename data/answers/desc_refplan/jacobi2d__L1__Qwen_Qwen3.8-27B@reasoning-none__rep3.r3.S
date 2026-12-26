    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (number of half-steps)
    leaq    (%rdi, %rdi), %rdi

    # broadcast 0.2 into ymm15
    movsd   .Lconst_0_2(%rip), %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm15

.Lhalfstep:
    testq   %rdi, %rdi
    jle     .Ldone

    # rsi = n, rdx = src, rcx = dst
    # r8  = i (row index, 1..n-2)
    # r9  = j (column index)
    # r10 = src row i
    # rbx = src row i-1
    # r12 = src row i+1
    # r11 = dst row i
    # rax = vector loop limit: 1 + ((n-2) & -4)
    # r13 = 8*n (stride per row in bytes)

    # Compute 8*n
    movq    %rsi, %r13
    salq    $3, %r13

    # rax = 1 + ((n-2) & -4), the end of vector part
    leaq    -2(%rsi), %rax             # rax = n - 2
    andq    $-4, %rax                  # rax = (n-2) & -4
    leaq    1(%rax), %rax              # rax = 1 + ((n-2) & -4)

    # Set up row pointers
    movq    $1, %r8                    # i = 1
    leaq    (%rdx, %rsi, 8), %r10      # r10 = src + 8*n (row 1)
    movq    %rdx, %rbx                 # rbx = src (row 0)
    leaq    (%rdx, %rsi, 16), %r12     # r12 = src + 16*n (row 2)
    leaq    (%rcx, %rsi, 8), %r11      # r11 = dst + 8*n (row 1)

.Lrow_loop:
    # i < n-1?  i.e. i+1 < n
    leaq    1(%r8), %r14               # temp: i + 1
    cmpq    %rsi, %r14
    jge     .Lrow_done

    # j = 1
    movq    $1, %r9

    # Vector loop: j from 1, step 4, while j < rax
.Lvec_loop:
    cmpq    %rax, %r9
    jge     .Lscalar_loop

    # Addresses
    leaq    (%r10, %r9, 8), %rax       # rax = r10 + 8*j

    # Load 5 vectors
    vmovupd -8(%rax), %ymm0            # left
    vmovupd (%rax), %ymm1              # center
    vmovupd 8(%rax), %ymm2             # right

    leaq    (%rbx, %r9, 8), %rax
    vmovupd (%rax), %ymm3              # top (row i-1)

    leaq    (%r12, %r9, 8), %rax
    vmovupd (%rax), %ymm4              # bottom (row i+1)

    # Sum in order: center + left + right + top + bottom
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm1, %ymm1

    # Store to dst row i, column j
    leaq    (%r11, %r9, 8), %rax
    vmovupd %ymm1, (%rax)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar loop: j from current, step 1, while j < n-1
    leaq    -1(%rsi), %r14
    cmpq    %r14, %r9
    jge     .Lrow_next

    # Load 5 scalars
    leaq    -8(%r10, %r9, 8), %rax     # left
    movsd   (%rax), %xmm0
    leaq    (%r10, %r9, 8), %rax
    movsd   (%rax), %xmm1              # center
    leaq    8(%r10, %r9, 8), %rax
    movsd   (%rax), %xmm2              # right
    leaq    (%rbx, %r9, 8), %rax
    movsd   (%rax), %xmm3              # top
    leaq    (%r12, %r9, 8), %rax
    movsd   (%rax), %xmm4              # bottom

    # Sum in order: center + left + right + top + bottom
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1

    # Multiply by 0.2
    mulsd   .Lconst_0_2(%rip), %xmm1

    # Store to dst row i, column j
    leaq    (%r11, %r9, 8), %rax
    movsd   %xmm1, (%rax)

    incq    %r9
    jmp     .Lscalar_loop

.Lrow_next:
    # Advance row pointers by 8*n and increment i
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # Swap src and dst
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .p2align 3
    .Lconst_0_2:
    .double 0.2

    .section .note.GNU-stack, "", @progbits
