.text
.globl bicg
.type bicg,@function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov 56(%rsp), %r15      # r = 7th arg (after 6 pushes: 8*6=48, +8 ret = 56)

    mov %rdi, %r10          # m
    mov %rsi, %r11          # n
    mov %rdx, %r12          # A
    mov %rcx, %r13          # s
    mov %r8, %r14           # q
    mov %r9, %rbp           # p

    # zero s[0..m-1]
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r10, %rcx
    mov %r13, %rdx
.zero_vec:
    cmp $4, %rcx
    jl .zero_tail
    vmovupd %ymm0, (%rdx)
    add $32, %rdx
    sub $4, %rcx
    jmp .zero_vec
.zero_tail:
    test %rcx, %rcx
    jz .zero_done
    vxorpd %xmm1, %xmm1, %xmm1
.zero_tail_loop:
    vmovsd %xmm1, (%rdx)
    add $8, %rdx
    dec %rcx
    jnz .zero_tail_loop
.zero_done:

    xor %r9, %r9            # i = 0 (row index), reuse r9 since p ptr saved in rbp
.row_loop:
    cmp %r9, %r11
    jle .row_done

    mov %r9, %rax
    imul %r10, %rax          # i*m
    lea (%r12,%rax,8), %rax  # rowptr = A + i*m*8  -> %rax = row pointer

    # load r[i], broadcast
    vmovsd (%r15,%r9,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = r[i] broadcast

    vxorpd %ymm3, %ymm3, %ymm3  # accumulator for q[i] (sum of A[i,j]*p[j])

    mov %rbp, %rbx           # p pointer
    mov %r13, %rcx           # s pointer
    mov %rax, %rdx           # row pointer copy
    mov %r10, %r8            # j count = m

.col_loop:
    cmp $4, %r8
    jl .col_tail

    vmovupd (%rdx), %ymm4        # A[i,j..j+3]
    vmovupd (%rbx), %ymm5        # p[j..j+3]
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3   # accumulate q partial

    vmovupd (%rcx), %ymm7        # s[j..j+3]
    vmulpd %ymm4, %ymm2, %ymm8   # A[i,j..j+3] * r[i]
    vaddpd %ymm8, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx)

    add $32, %rdx
    add $32, %rbx
    add $32, %rcx
    sub $4, %r8
    jmp .col_loop

.col_tail:
    test %r8, %r8
    jz .col_done
.col_tail_loop:
    vmovsd (%rdx), %xmm4
    vmovsd (%rbx), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm3, %xmm9
    vmovsd %xmm9, %xmm9, %xmm3   # keep low lane updated; move into xmm3 low

    vmovsd (%rcx), %xmm7
    vmulsd %xmm4, %xmm2, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmovsd %xmm7, (%rcx)

    add $8, %rdx
    add $8, %rbx
    add $8, %rcx
    dec %r8
    jnz .col_tail_loop
.col_done:

    # horizontal sum of ymm3 into scalar, add to the scalar-tail accumulation
    # Note: during the vector loop, tail scalar sums were accumulated into xmm3 low lane directly above.
    vextractf128 $1, %ymm3, %xmm9
    vaddpd %xmm9, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%r9,8)

    inc %r9
    jmp .row_loop
.row_done:

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg
