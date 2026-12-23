    .section .text
    .globl bicg
    .type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th arg r (double*) is passed on the stack

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq 48(%rsp), %r11        # r pointer (7th argument)

    # -------- zero s[0 .. m-1] --------
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r10, %r10
.zero_loop:
    mov %rdi, %rax
    sub %r10, %rax
    cmp $4, %rax
    jl .zero_tail
    vmovupd %ymm0, (%rcx,%r10,8)
    add $4, %r10
    jmp .zero_loop
.zero_tail:
    cmp %rdi, %r10
    jge .zero_done
    vmovsd %xmm0, (%rcx,%r10,8)
    inc %r10
    jmp .zero_tail
.zero_done:

    # -------- main loop over rows i = 0 .. n-1 --------
    xor %r12, %r12              # i = 0
    mov %rdx, %r13               # row pointer = A
    mov %rdi, %r15
    shl $3, %r15                  # row stride in bytes = m*8

.row_loop:
    cmp %rsi, %r12
    jge .finish

    vbroadcastsd (%r11,%r12,8), %ymm1   # ri broadcast
    vxorpd %ymm2, %ymm2, %ymm2            # qi vector accumulator
    vxorpd %xmm8, %xmm8, %xmm8             # qi scalar (tail) accumulator

    xor %r14, %r14                           # j = 0
.col_loop:
    mov %rdi, %rax
    sub %r14, %rax
    cmp $4, %rax
    jl .col_tail

    vmovupd (%r13,%r14,8), %ymm3        # A[i][j..j+3]
    vmovupd (%r9,%r14,8), %ymm4          # p[j..j+3]
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmulpd %ymm1, %ymm3, %ymm6
    vmovupd (%rcx,%r14,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%r14,8)

    add $4, %r14
    jmp .col_loop

.col_tail:
    cmp %rdi, %r14
    jge .col_done

    vmovsd (%r13,%r14,8), %xmm3
    vmovsd (%r9,%r14,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8

    vmovsd (%r11,%r12,8), %xmm9
    vmulsd %xmm9, %xmm3, %xmm6
    vmovsd (%rcx,%r14,8), %xmm10
    vaddsd %xmm6, %xmm10, %xmm10
    vmovsd %xmm10, (%rcx,%r14,8)

    inc %r14
    jmp .col_tail

.col_done:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm8, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%r12,8)

    add %r15, %r13
    inc %r12
    jmp .row_loop

.finish:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size bicg, .-bicg
