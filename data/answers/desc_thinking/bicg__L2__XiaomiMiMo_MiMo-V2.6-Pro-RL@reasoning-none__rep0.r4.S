    .globl bicg
    .size bicg, .-bicg
    .type bicg, @function
    .text
bicg:
    # System V ABI: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

    # Grab the stack argument before we push anything
    mov 8(%rsp), %rax

    # Preserve callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Pin arguments to registers for the duration of the function
    mov %rax, %r14            # r14 = r
    mov %rdi, %r15            # r15 = m
    mov %rsi, %rbp            # rbp = n
    mov %rdx, %r11            # r11 = A
    mov %rcx, %r12            # r12 = s
    mov %r8,  %r13            # r13 = q
    mov %r9,  %rbx            # rbx = p

    # Zero out s[0..m-1]
    xor %eax, %eax
    mov %r12, %rdi
    mov %r15, %rcx
    rep stosq

    xor %r10d, %r10d          # i = 0

row_loop:
    # rdi = &A[i][0]
    mov %r10, %rax
    imul %r15, %rax
    lea (%r11, %rax, 8), %rdi

    # ymm1 = broadcast r[i]
    vbroadcastsd (%r14, %r10, 8), %ymm1

    # xmm2 = q accumulator (scalar running sum)
    vxorpd %xmm2, %xmm2, %xmm2

    xor %edx, %edx            # j = 0

    # ----- Vectorized inner loop: 4 columns per iteration -----
vec_loop:
    mov %r15, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jl vec_done

    vmovupd (%rdi, %rdx, 8), %ymm0      # A[i][j..j+3]
    vmovupd (%rbx, %rdx, 8), %ymm5      # p[j..j+3]

    # qacc_vec += A[i][j..j+3] * p[j..j+3]
    vmulpd %ymm5, %ymm0, %ymm6
    vaddpd %ymm6, %ymm8, %ymm8

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm4, (%r12, %rdx, 8), %ymm7
    vmovupd %ymm7, (%r12, %rdx, 8)

    add $4, %rdx
    jmp vec_loop

vec_done:
    # Reduce ymm8 -> scalar sum in xmm8[0], add to xmm2
    vextractf128 $1, %ymm8, %xmm6
    vaddpd %xmm6, %xmm8, %xmm8
    vunpcklpd %xmm8, %xmm8, %xmm6
    vaddpd %xmm6, %xmm8, %xmm8
    vunpcklpd %xmm8, %xmm8, %xmm6       # now xmm6[0] = total vector sum
    vaddsd %xmm6, %xmm2, %xmm2

    # ----- Scalar tail -----
scalar_loop:
    cmp %rdx, %r15
    jle scalar_done

    vmovsd (%rdi, %rdx, 8), %xmm0       # A[i][j]
    vmovsd (%rbx, %rdx, 8), %xmm5       # p[j]

    vmulsd %xmm5, %xmm0, %xmm7
    vaddsd %xmm7, %xmm2, %xmm2

    vmulsd %xmm1, %xmm0, %xmm0          # A[i][j] * r[i]
    vaddsd %xmm0, (%r12, %rdx, 8), %xmm7
    vmovsd %xmm7, (%r12, %rdx, 8)

    inc %rdx
    jmp scalar_loop

scalar_done:
    vmovsd %xmm2, (%r13, %r10, 8)       # q[i] = sum

    inc %r10
    cmp %r10, %rbp
    jne row_loop

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
