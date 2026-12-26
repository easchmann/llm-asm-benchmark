.globl heat3d
.text

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx             # tsteps
    movq %rsi, %r12             # n
    movq %rdx, %r13             # A
    movq %rcx, %r14             # B

    # Compute strides
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax
    movq %rax, %r15             # i_stride = n*n*8

    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11             # j_stride = n*8

    leaq -2(%r12), %rbp         # n-2 (last interior index)

.Ltstep:
    testq %rbx, %rbx
    jz .Ldone
    decq %rbx

    # ---------- Sweep 1: B = f(A) ----------
    movq $1, %r8                # i
.Li1:
    cmpq %rbp, %r8
    jg .Lend_i1

    movq %r8, %rax
    imulq %r15, %rax
    movq %rax, %r9              # base_i

    movq $1, %r10               # j
.Lj1:
    cmpq %rbp, %r10
    jg .Lend_j1

    movq %r10, %rax
    imulq %r11, %rax            # j_offset

    # A_cur = A + base_i + j_offset
    movq %r13, %rsi
    addq %r9, %rsi
    addq %rax, %rsi

    # B_cur = B + base_i + j_offset
    movq %r14, %rdi
    addq %r9, %rdi
    addq %rax, %rdi

    # A_prev_i = A + base_i - i_stride + j_offset
    movq %r13, %rcx
    addq %r9, %rcx
    subq %r15, %rcx
    addq %rax, %rcx

    # A_next_i = A + base_i + i_stride + j_offset
    movq %r13, %rdx
    addq %r9, %rdx
    addq %r15, %rdx
    addq %rax, %rdx

    # A_prev_j = A + base_i + j_offset - j_stride
    movq %r13, %rsi2
    addq %r9, %rsi2
    addq %rax, %rsi2
    subq %r11, %rsi2

    # A_next_j = A + base_i + j_offset + j_stride
    movq %r13, %rdi2
    addq %r9, %rdi2
    addq %rax, %rdi2
    addq %r11, %rdi2

    # Save j_offset and base_i for pointer restoration
    pushq %rax
    pushq %r9

    # k loop: k from 1 to n-2
    movq $1, %r9                # k
.Lk1:
    cmpq %rbp, %r9
    jg .Lend_k1

    movsd -8(%rsi), %xmm0       # left
    movsd (%rsi), %xmm1         # center
    movsd 8(%rsi), %xmm2        # right
    movsd (%rcx), %xmm3         # prev_i
    movsd (%rdx), %xmm4         # next_i
    movsd (%rsi2), %xmm5        # prev_j
    movsd (%rdi2), %xmm6        # next_j

    # sum = left+right+prev_i+next_i+prev_j+next_j
    addsd %xmm0, %xmm2          # left+right
    addsd %xmm3, %xmm4          # prev_i+next_i
    addsd %xmm5, %xmm6          # prev_j+next_j
    addsd %xmm2, %xmm4          # (left+right) + (prev_i+next_i)
    addsd %xmm4, %xmm6          # total

    # 6*center
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7

    subsd %xmm7, %xmm6          # sum - 6*center
    mulsd .L_scale(%rip), %xmm6 # * 0.125
    addsd %xmm1, %xmm6          # + center
    movsd %xmm6, (%rdi)

    # Advance pointers by 8
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi2
    addq $8, %rdi2

    incq %r9
    jmp .Lk1

.Lend_k1:
    popq %r9                    # restore base_i
    popq %rax                   # restore j_offset
    incq %r10                   # j++
    jmp .Lj1

.Lend_j1:
    incq %r8                    # i++
    jmp .Li1

.Lend_i1:

    # ---------- Sweep 2: A = f(B) ----------
    movq $1, %r8                # i
.Li2:
    cmpq %rbp, %r8
    jg .Lend_i2

    movq %r8, %rax
    imulq %r15, %rax
    movq %rax, %r9              # base_i

    movq $1, %r10               # j
.Lj2:
    cmpq %rbp, %r10
    jg .Lend_j2

    movq %r10, %rax
    imulq %r11, %rax            # j_offset

    # B_cur = B + base_i + j_offset
    movq %r14, %rsi
    addq %r9, %rsi
    addq %rax, %rsi

    # A_cur = A + base_i + j_offset
    movq %r13, %rdi
    addq %r9, %rdi
    addq %rax, %rdi

    # B_prev_i = B + base_i - i_stride + j_offset
    movq %r14, %rcx
    addq %r9, %rcx
    subq %r15, %rcx
    addq %rax, %rcx

    # B_next_i = B + base_i + i_stride + j_offset
    movq %r14, %rdx
    addq %r9, %rdx
    addq %r15, %rdx
    addq %rax, %rdx

    # B_prev_j = B + base_i + j_offset - j_stride
    movq %r14, %rsi2
    addq %r9, %rsi2
    addq %rax, %rsi2
    subq %r11, %rsi2

    # B_next_j = B + base_i + j_offset + j_stride
    movq %r14, %rdi2
    addq %r9, %rdi2
    addq %rax, %rdi2
    addq %r11, %rdi2

    pushq %rax
    pushq %r9

    movq $1, %r9                # k
.Lk2:
    cmpq %rbp, %r9
    jg .Lend_k2

    movsd -8(%rsi), %xmm0       # left
    movsd (%rsi), %xmm1         # center
    movsd 8(%rsi), %xmm2        # right
    movsd (%rcx), %xmm3         # prev_i
    movsd (%rdx), %xmm4         # next_i
    movsd (%rsi2), %xmm5        # prev_j
    movsd (%rdi2), %xmm6        # next_j

    addsd %xmm0, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6

    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7

    subsd %xmm7, %xmm6
    mulsd .L_scale(%rip), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, (%rdi)

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi2
    addq $8, %rdi2

    incq %r9
    jmp .Lk2

.Lend_k2:
    popq %r9
    popq %rax
    incq %r10
    jmp .Lj2

.Lend_j2:
    incq %r8
    jmp .Li2

.Lend_i2:

    jmp .Ltstep

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.L_scale:
    .double 0.125
