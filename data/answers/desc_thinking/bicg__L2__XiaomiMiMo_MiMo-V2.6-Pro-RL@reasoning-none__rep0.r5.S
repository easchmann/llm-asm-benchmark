    .text
    .globl bicg
    .type bicg, @function
bicg:
    # System V ABI: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

    # Grab stack argument before pushing
    mov 8(%rsp), %rax

    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rax, %r14            # r14 = r (pointer)
    mov %rdi, %r15            # r15 = m
    mov %rsi, %rbp            # rbp = n
    mov %rdx, %r11            # r11 = A
    mov %rcx, %r12            # r12 = s
    mov %r8,  %r13            # r13 = q
    mov %r9,  %rbx            # rbx = p

    # Zero s[0..m-1] using AVX stores (safe any m)
    vzeroupper
    lea (%r12, %r15, 8), %rdi    # rdi = &s[m]
    mov %r12, %rdx               # rdx = &s[0]
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3

    mov %rdi, %rax
    sub %rdx, %rax               # rax = 8*m bytes
    cmp $128, %rax
    jl zero_small

    # Align rdx to 32 bytes
    test $7, %edx
    jz zero_aligned_pre
    movq %xmm0, (%rdx)
    add $8, %rdx
    jmp zero_small_check
zero_small_check:
    cmp %rdi, %rdx
    jae zero_done
zero_aligned_pre:
    test $31, %edx
    jz zero_aligned_pre2
    movq %xmm0, (%rdx)
    add $8, %rdx
zero_aligned_pre2:
    mov %rdi, %rax
    sub %rdx, %rax
    cmp $128, %rax
    jb zero_small
zero_aligned_pre3:
    # 128-byte stores
    cmp $128, %rax
    jb zero_tail64
    vmovapd %ymm0, (%rdx)
    vmovapd %ymm1, 32(%rdx)
    vmovapd %ymm2, 64(%rdx)
    vmovapd %ymm3, 96(%rdx)
    add $128, %rdx
    sub $128, %rax
    jmp zero_aligned_pre3
zero_tail64:
    cmp $64, %rax
    jb zero_tail32
    vmovapd %ymm0, (%rdx)
    vmovapd %ymm1, 32(%rdx)
    add $64, %rdx
    sub $64, %rax
zero_tail32:
    cmp $32, %rax
    jb zero_small
    vmovapd %ymm0, (%rdx)
    add $32, %rdx
zero_small:
    cmp %rdi, %rdx
    jae zero_done
zero_small_loop:
    movq %xmm0, (%rdx)
    add $8, %rdx
    cmp %rdi, %rdx
    jb zero_small_loop
zero_done:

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

    # ymm8 = vector accumulator for q sum
    vpxor %ymm8, %ymm8, %ymm8

    xor %edx, %edx            # j = 0

vec_loop:
    mov %r15, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jl vec_done

    vmovupd (%rdi, %rdx, 8), %ymm0      # A[i][j..j+3]
    vmovupd (%rbx, %rdx, 8), %ymm5      # p[j..j+3]

    # qacc_vec += A[i][j..j+3] * p[j..j+3]
    vmulpd %ymm5, %ymm0, %ymm6
    vaddpd %ymm8, %ymm8, %ymm8          # dummy to keep ymm8 naming
    vaddpd %ymm6, %ymm8, %ymm8

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd %ymm1, %ymm0, %ymm4
    vaddpd (%r12, %rdx, 8), %ymm4, %ymm7
    vmovupd %ymm7, (%r12, %rdx, 8)

    add $4, %rdx
    jmp vec_loop

vec_done:
    # Reduce ymm8 -> scalar sum in xmm2
    vextractf128 $1, %ymm8, %xmm6
    vaddpd %ymm8, %xmm8, %ymm8
    vaddpd %xmm6, %xmm8, %xmm8
    vunpcklpd %xmm8, %xmm8, %xmm6
    vaddpd %xmm8, %xmm6, %xmm8
    vaddsd %xmm8, %xmm2, %xmm2

    # ----- Scalar tail -----
scalar_loop:
    cmp %rdx, %r15
    jle scalar_done

    vmovsd (%rdi, %rdx, 8), %xmm0       # A[i][j]
    vmovsd (%rbx, %rdx, 8), %xmm5       # p[j]

    vmulsd %xmm5, %xmm0, %xmm7
    vaddsd %xmm7, %xmm2, %xmm2

    vmulsd %ymm1, %ymm0, %ymm0          # A[i][j] * r[i]
    vaddsd (%r12, %rdx, 8), %xmm0, %xmm7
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

    .size bicg, .-bicg
