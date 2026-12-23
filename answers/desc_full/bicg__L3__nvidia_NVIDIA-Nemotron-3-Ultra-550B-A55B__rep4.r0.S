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

    # Zero out s array (m doubles)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    movq    %r12, %rax             # m
    xorq    %rcx, %rcx             # index = 0
    shrq    $2, %rax               # rax = m/4
    testq   %rax, %rax
    jz      zero_remainder
zero_loop_4:
    vmovupd %ymm0, (%r15, %rcx, 8)
    addq    $4, %rcx
    decq    %rax
    jnz     zero_loop_4
zero_remainder:
    movq    %r12, %rax
    andq    $3, %rax               # rax = m%4
    testq   %rax, %rax
    jz      zero_done
zero_rem_loop:
    movq    $0, (%r15, %rcx, 8)
    incq    %rcx
    decq    %rax
    jnz     zero_rem_loop
zero_done:

    # Main loop over i (0 to n-1)
    testq   %r11, %r11
    jz      end_main_loop
    xorq    %rsi, %rsi             # i = 0

i_loop:
    # Compute row_base = A + i * m
    imulq   %r12, %rsi, %rdi       # rdi = i * m
    addq    %r14, %rdi             # rdi = A + i*m

    # Load r[i] and broadcast to ymm1
    vmovsd  (%r10, %rsi, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Zero q vector accumulator (ymm0) and scalar remainder accumulator (xmm6)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm6, %xmm6, %xmm6

    # Vectorized inner loop over j (step 4)
    xorq    %rcx, %rcx             # j = 0
    movq    %r12, %rax
    shrq    $2, %rax               # rax = m/4
    testq   %rax, %rax
    jz      vec_done

vec_loop:
    vmovupd (%rdi, %rcx, 8), %ymm2         # load A[i, j:j+3]
    vmovupd (%r13, %rcx, 8), %ymm3         # load p[j:j+3]
    vmulpd  %ymm2, %ymm3, %ymm5            # ymm5 = A * p
    vaddpd  %ymm5, %ymm0, %ymm0            # q_vec += ymm5
    vmovupd (%r15, %rcx, 8), %ymm4         # load s[j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm5            # ymm5 = A * r[i]
    vaddpd  %ymm5, %ymm4, %ymm4            # s_vec += ymm5
    vmovupd %ymm4, (%r15, %rcx, 8)         # store s[j:j+3]
    addq    $4, %rcx
    decq    %rax
    jnz     vec_loop

vec_done:
    # Remainder loop (m % 4)
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      hsum

rem_loop:
    vmovsd  (%rdi, %rcx, 8), %xmm2         # A[i, j]
    vmovsd  (%r13, %rcx, 8), %xmm3         # p[j]
    vmulsd  %xmm2, %xmm3, %xmm5            # xmm5 = A * p
    vaddsd  %xmm5, %xmm6, %xmm6            # q_scalar += xmm5
    vmovsd  (%r15, %rcx, 8), %xmm4         # s[j]
    vmulsd  %xmm2, %xmm1, %xmm5            # xmm5 = A * r[i]
    vaddsd  %xmm5, %xmm4, %xmm4            # s[j] += xmm5
    vmovsd  %xmm4, (%r15, %rcx, 8)         # store s[j]
    incq    %rcx
    decq    %rax
    jnz     rem_loop

hsum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm7          # high 128 bits
    vaddpd  %xmm7, %xmm0, %xmm0            # add low + high
    vhaddpd %xmm0, %xmm0, %xmm0            # horizontal add
    vhaddpd %xmm0, %xmm0, %xmm0            # sum in low 64 bits
    # Add scalar remainder
    vaddsd  %xmm6, %xmm0, %xmm0
    # Store q[i]
    vmovsd  %xmm0, (%rbx, %rsi, 8)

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
