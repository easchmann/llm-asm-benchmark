.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing registers
    movq    8(%rsp), %r10          # r

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to saved registers
    movq    %rdi, %r12             # m
    movq    %rsi, %r11             # n
    movq    %rdx, %r14             # A
    movq    %rcx, %r15             # s
    movq    %r8,  %rbx             # q
    movq    %r9,  %r13             # p

    # Zero out s array (m doubles) using SSE2 (2 doubles per iteration)
    xorpd   %xmm0, %xmm0           # xmm0 = 0
    movq    %r12, %rax             # m
    xorq    %rcx, %rcx             # index = 0
    shrq    $1, %rax               # rax = m/2
    testq   %rax, %rax
    jz      zero_remainder
zero_loop_2:
    movupd  %xmm0, (%r15, %rcx, 8)
    addq    $2, %rcx
    decq    %rax
    jnz     zero_loop_2
zero_remainder:
    movq    %r12, %rax
    andq    $1, %rax               # rax = m%2
    testq   %rax, %rax
    jz      zero_done
    movq    $0, (%r15, %rcx, 8)
zero_done:

    # Main loop over i (0 to n-1)
    testq   %r11, %r11
    jz      end_main_loop
    xorq    %rsi, %rsi             # i = 0

i_loop:
    # Compute row_base = A + i * m
    imulq   %r12, %rsi, %rdi       # rdi = i * m
    addq    %r14, %rdi             # rdi = A + i*m

    # Load r[i] and broadcast to xmm1 (both slots)
    movsd   (%r10, %rsi, 8), %xmm1
    unpcklpd %xmm1, %xmm1          # duplicate low 64 bits to high

    # Zero q vector accumulator (xmm2) and scalar remainder accumulator (xmm3)
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Vectorized inner loop over j (step 2)
    xorq    %rcx, %rcx             # j = 0
    movq    %r12, %rax
    shrq    $1, %rax               # rax = m/2
    testq   %rax, %rax
    jz      vec_done

vec_loop:
    movupd  (%rdi, %rcx, 8), %xmm4         # load A[i, j:j+1]
    movupd  (%r13, %rcx, 8), %xmm5         # load p[j:j+1]
    mulpd   %xmm4, %xmm5                   # xmm5 = A * p
    addpd   %xmm5, %xmm2                   # q_vec += xmm5
    movupd  (%r15, %rcx, 8), %xmm6         # load s[j:j+1]
    mulpd   %xmm4, %xmm1                   # xmm4 = A * r[i] (xmm1 is broadcasted)
    addpd   %xmm4, %xmm6                   # s_vec += xmm4
    movupd  %xmm6, (%r15, %rcx, 8)         # store s[j:j+1]
    addq    $2, %rcx
    decq    %rax
    jnz     vec_loop

vec_done:
    # Remainder loop (m % 2)
    movq    %r12, %rax
    andq    $1, %rax
    testq   %rax, %rax
    jz      hsum

rem_loop:
    movsd   (%rdi, %rcx, 8), %xmm4         # A[i, j]
    movsd   (%r13, %rcx, 8), %xmm5         # p[j]
    mulsd   %xmm4, %xmm5                   # xmm5 = A * p
    addsd   %xmm5, %xmm3                   # q_scalar += xmm5
    movsd   (%r15, %rcx, 8), %xmm6         # s[j]
    mulsd   %xmm4, %xmm1                   # xmm4 = A * r[i] (xmm1 low slot)
    addsd   %xmm4, %xmm6                   # s[j] += xmm4
    movsd   %xmm6, (%r15, %rcx, 8)         # store s[j]
    incq    %rcx
    decq    %rax
    jnz     rem_loop

hsum:
    # Horizontal sum of xmm2 (2 doubles) -> xmm2 low
    movhlps %xmm2, %xmm4                   # xmm4 = high 64 bits of xmm2
    addsd   %xmm4, %xmm2                   # xmm2 low = sum of two
    # Add scalar remainder
    addsd   %xmm3, %xmm2
    # Store q[i]
    movsd   %xmm2, (%rbx, %rsi, 8)

    # Next i
    incq    %rsi
    cmpq    %r11, %rsi
    jne     i_loop

end_main_loop:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
