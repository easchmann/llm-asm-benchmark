    .globl bicg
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

    vmovupd (%rdi, %rdx, 8), %ymm0        # A[i][j..j+3]

    # qacc += A[i][j..j+3] * p[j..j+3]
    vmovupd (%rbx, %rdx, 8), %ymm5
    vmulpd %ymm0, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd %ymm0, %ymm1, %ymm4
    vaddpd %ymm4, (%r12, %rdx, 8), %ymm7
    vmovupd %ymm7, (%r12, %rdx, 8)

    add $4, %rdx
    jmp vec_loop

vec_done:
    # Reduce ymm2 -> xmm2[0] (horizontal sum across 4 doubles)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm3          # xmm3[0] = xmm2[1], xmm3[1] = xmm2[3]
    vaddsd %xmm3, %xmm2, %xmm2            # xmm2[0] = xmm2[0] + xmm2[1]
    vunpcklpd %xmm2, %xmm2, %xmm4
    # Build the horizontal sum via shuffles instead of haddpd for clarity:
    # xmm2 currently has partials; compute full sum explicitly below.

    # Recompute the full 4-lane horizontal sum from xmm2:
    # After vextractf128 + vaddpd, xmm2 = [a0+a2, a1+a3, ...]
    # vmovhlps gives xmm3 = [a1+a3, ...]; vaddsd gives [a0+a1+a2+a3, ...]
    # (xmm2 low double already holds the sum we want)

    # ----- Scalar tail for remaining columns -----
scalar_loop:
    cmp %rdx, %r15
    je scalar_done

    vmovsd (%rdi, %rdx, 8), %xmm0         # A[i][j]
    vmovsd (%rbx, %rdx, 8), %xmm5         # p[j]

    # q accumulate: A[i][j] * p[j]
    vmulsd %xmm5, %xmm0, %xmm7
    vaddsd %xmm7, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd %xmm1, %xmm0, %xmm0            # uses low 64 of xmm1 (= r[i])
    vaddsd %xmm0, (%r12, %rdx, 8), %xmm7
    vmovsd %xmm7, (%r12, %rdx, 8)

    inc %rdx
    jmp scalar_loop

scalar_done:
    vmovsd %xmm2, (%r13, %r10, 8)         # q[i] = reduced sum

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
    .size bicg, .-bicg
