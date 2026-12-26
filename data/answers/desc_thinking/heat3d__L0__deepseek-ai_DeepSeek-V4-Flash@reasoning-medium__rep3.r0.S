    .text
    .globl heat3d
heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %rbx          # A
    movq    %rcx, %rbp          # B

    # sq_n = n * n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %r14          # sq_n

    # n_minus_1 = n - 1
    movq    %r13, %r11
    decq    %r11                # r11 = n-1

    # t = 0
    xorl    %r15d, %r15d

t_loop:
    cmpq    %r12, %r15
    jge     t_loop_end

    # ---------- Pass 1: B = stencil(A) ----------
    movq    $1, %r8             # i = 1
i_loop1:
    cmpq    %r11, %r8
    jge     i_loop1_end
    movq    $1, %r9             # j = 1
j_loop1:
    cmpq    %r11, %r9
    jge     j_loop1_end

    # compute base_offset = ((i*n + j)*n)
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r13, %rax

    movq    $1, %r10            # k = 1
k_loop1:
    cmpq    %r11, %r10
    jge     k_loop1_end

    # offset = base_offset + k
    movq    %rax, %rdx
    addq    %r10, %rdx

    # load A values (source = rbx)
    leaq    (%rbx,%rdx,8), %rcx
    movsd   (%rcx), %xmm0       # A[center]

    movq    %rdx, %rsi
    addq    %r14, %rsi
    leaq    (%rbx,%rsi,8), %rdi
    movsd   (%rdi), %xmm1       # A[i+1]

    movq    %rdx, %rsi
    subq    %r14, %rsi
    leaq    (%rbx,%rsi,8), %rdi
    movsd   (%rdi), %xmm2       # A[i-1]

    movq    %rdx, %rsi
    addq    %r13, %rsi
    leaq    (%rbx,%rsi,8), %rdi
    movsd   (%rdi), %xmm3       # A[j+1]

    movq    %rdx, %rsi
    subq    %r13, %rsi
    leaq    (%rbx,%rsi,8), %rdi
    movsd   (%rdi), %xmm4       # A[j-1]

    leaq    8(%rcx), %rdi
    movsd   (%rdi), %xmm5       # A[k+1]
    leaq    -8(%rcx), %rdi
    movsd   (%rdi), %xmm6       # A[k-1]

    # compute sum6 = A[i+1]+A[i-1]+A[j+1]+A[j-1]+A[k+1]+A[k-1]
    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    # 6 * center
    movsd   const_6(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm7        # sum6 - 6*center
    mulsd   const_0125(%rip), %xmm7
    addsd   %xmm0, %xmm7

    # store to B (destination = rbp)
    leaq    (%rbp,%rdx,8), %rdi
    movsd   %xmm7, (%rdi)

    incq    %r10
    jmp     k_loop1
k_loop1_end:
    incq    %r9
    jmp     j_loop1
j_loop1_end:
    incq    %r8
    jmp     i_loop1
i_loop1_end:

    # ---------- Pass 2: A = stencil(B) ----------
    movq    $1, %r8             # i = 1
i_loop2:
    cmpq    %r11, %r8
    jge     i_loop2_end
    movq    $1, %r9             # j = 1
j_loop2:
    cmpq    %r11, %r9
    jge     j_loop2_end

    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r13, %rax

    movq    $1, %r10            # k = 1
k_loop2:
    cmpq    %r11, %r10
    jge     k_loop2_end

    movq    %rax, %rdx
    addq    %r10, %rdx

    # load B values (source = rbp)
    leaq    (%rbp,%rdx,8), %rcx
    movsd   (%rcx), %xmm0       # B[center]

    movq    %rdx, %rsi
    addq    %r14, %rsi
    leaq    (%rbp,%rsi,8), %rdi
    movsd   (%rdi), %xmm1       # B[i+1]

    movq    %rdx, %rsi
    subq    %r14, %rsi
    leaq    (%rbp,%rsi,8), %rdi
    movsd   (%rdi), %xmm2       # B[i-1]

    movq    %rdx, %rsi
    addq    %r13, %rsi
    leaq    (%rbp,%rsi,8), %rdi
    movsd   (%rdi), %xmm3       # B[j+1]

    movq    %rdx, %rsi
    subq    %r13, %rsi
    leaq    (%rbp,%rsi,8), %rdi
    movsd   (%rdi), %xmm4       # B[j-1]

    leaq    8(%rcx), %rdi
    movsd   (%rdi), %xmm5       # B[k+1]
    leaq    -8(%rcx), %rdi
    movsd   (%rdi), %xmm6       # B[k-1]

    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    movsd   const_6(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm7
    mulsd   const_0125(%rip), %xmm7
    addsd   %xmm0, %xmm7

    # store to A (destination = rbx)
    leaq    (%rbx,%rdx,8), %rdi
    movsd   %xmm7, (%rdi)

    incq    %r10
    jmp     k_loop2
k_loop2_end:
    incq    %r9
    jmp     j_loop2
j_loop2_end:
    incq    %r8
    jmp     i_loop2
i_loop2_end:

    incq    %r15
    jmp     t_loop
t_loop_end:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
const_6:
    .double 6.0
const_0125:
    .double 0.125
