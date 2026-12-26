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
    mov %rdx, %r11            # r11 = A  (r11 is safe: no function calls)
    mov %rcx, %r12            # r12 = s
    mov %r8,  %r13            # r13 = q
    mov %r9,  %rbx            # rbx = p

    # Zero out s[0..m-1] (m doubles = m qwords)
    xor %eax, %eax
    mov %r12, %rdi
    mov %r15, %rcx
    rep stosq

    xor %r10d, %r10d          # i = 0

row_loop:
    # rax = &A[i][0] = A + (i*m)*8 bytes
    mov %r10, %rax
    imul %r15, %rax
    lea (%r11, %rax, 8), %rdi

    # ymm1 = broadcast r[i] to all 4 doubles
    vbroadcastsd (%r14, %r10, 8), %ymm1

    # ymm2 = q accumulator (vector partials)
    vpxor %ymm2, %ymm2, %ymm2

    xor %edx, %edx            # j = 0

    # ----- Vectorized inner loop: 4 columns per iteration (AVX) -----
vec_loop:
    mov %r15, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jl vec_done

    # Load A[i][j..j+3] into ymm0
    vmovupd (%rdi, %rdx, 8), %ymm0

    # Load p[j..j+3] into ymm5
    vmovupd (%rbx, %rdx, 8), %ymm5

    # qacc += A[i][j..j+3] * p[j..j+3]
    vmulpd %ymm5, %ymm0, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm4, (%r12, %rdx, 8), %ymm7
    vmovupd %ymm7, (%r12, %rdx, 8)

    add $4, %rdx
    jmp vec_loop

vec_done:
    # Reduce ymm2 -> scalar sum
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2        # add high 128 to low 128
    vhaddpd %xmm2, %xmm2, %xmm2       # now xmm2[0] = sum of 2 pairs, xmm2[1] = same
    # xmm2[0] holds the full sum
    vmovsd %xmm2, %xmm8, %xmm8        # save scalar partial sum in xmm8[0]
    # Actually let's just use xmm2 directly but need to be careful it only changes low elements
    # Let's just exract to a GPR-free approach: use vmovsd to keep it safe
    # We'll just use xmm2 as our running scalar q accumulator.

    # ----- Scalar tail for remaining columns -----
scalar_loop:
    cmp %rdx, %r15
    jle scalar_done

    # Load A[i][j] into xmm0
    vmovsd (%rdi, %rdx, 8), %xmm0

    # Load p[j] into xmm5
    vmovsd (%rbx, %rdx, 8), %xmm5

    # q accumulate: A[i][j] * p[j]
    vmulsd %xmm5, %xmm0, %xmm7
    vaddsd %xmm7, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    # Extract r[i] into xmm9 (scalar)
    # xmm1 has r[i] broadcast; just use it directly in scalar mul (uses low 64)
    vmulsd %xmm1, %xmm0, %xmm0        # uses low 64 of xmm1 (= r[i])
    vaddsd %xmm0, (%r12, %rdx, 8), %xmm7
    vmovsd %xmm7, (%r12, %rdx, 8)

    inc %rdx
    jmp scalar_loop

scalar_done:
    vmovsd %xmm2, (%r13, %r10, 8)     # q[i] = reduced sum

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
