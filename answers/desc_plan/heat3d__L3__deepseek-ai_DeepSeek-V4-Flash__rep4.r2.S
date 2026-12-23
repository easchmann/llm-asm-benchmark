.globl heat3d
.text

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %rbx             # tsteps
    movq %rsi, %r12             # n
    movq %rdx, %r13             # A
    movq %rcx, %r14             # B

    # Strides
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax
    movq %rax, %r15             # i_stride = n*n*8

    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11             # j_stride = n*8

    leaq -2(%r12), %rbp         # n-2

    vbroadcastsd .L_scale(%rip), %ymm15

.Ltloop:
    testq %rbx, %rbx
    jz .Ldone
    decq %rbx

    # ----- Sweep 1: B = f(A) -----
    movq $1, %r9                # i
.Li1:
    cmpq %rbp, %r9
    jg .Lend_i1

    # Compute base_i = i * i_stride
    movq %r9, %rax
    imulq %r15, %rax
    movq %rax, %r10             # base_i

    movq $1, %rdx               # j
.Lj1:
    cmpq %rbp, %rdx
    jg .Lend_j1

    # Compute j_offset = j * j_stride
    movq %rdx, %rax
    imulq %r11, %rax            # j_offset

    # Set up pointers: src = A + base_i + j_offset, dst = B + same
    leaq (%r13,%r10), %rsi
    addq %rax, %rsi             # A_cur

    leaq (%r14,%r10), %rdi
    addq %rax, %rdi             # B_cur

    # Neighbor pointers
    # prev_i = A + (base_i - i_stride) + j_offset
    movq %r10, %rcx
    subq %r15, %rcx
    addq %r13, %rcx
    addq %rax, %rcx             # A_prev_i

    # next_i = A + (base_i + i_stride) + j_offset
    movq %r10, %r8
    addq %r15, %r8
    addq %r13, %r8
    addq %rax, %r8              # A_next_i

    # prev_j = A + base_i + (j_offset - j_stride)
    movq %rax, %r9
    subq %r11, %r9
    addq %r13, %r9
    addq %r10, %r9              # A_prev_j

    # next_j = A + base_i + (j_offset + j_stride)
    movq %rax, %r11
    addq %r11, %r11             # careful - this corrupts j_stride
    # Actually we need to keep j_stride. Let me use a temp register
    movq %rax, %r11_temp        # can't - no temp register available
    # Let me use rbp for j_stride temporarily
    # No - this is getting too messy

    # I'll take a different approach - use explicit stack saves
    subq $32, %rsp
    movq %rax, 0(%rsp)          # j_offset
    movq %r11, 8(%rsp)          # j_stride
    movq %r15, 16(%rsp)         # i_stride

    # prev_j
    movq %r13, %rax
    addq %r10, %rax
    subq 8(%rsp), %rax
    movq %rax, %r9              # A_prev_j

    # next_j
    movq %r13, %rax
    addq %r10, %rax
    addq 8(%rsp), %rax
    movq %rax, %rbp             # A_next_j

    # Restore registers
    movq 0(%rsp), %rax
    movq 8(%rsp), %r11
    movq 16(%rsp), %r15
    addq $24, %rsp

    # k loop - scalar only for simplicity (we can vectorize later)
    movq $1, %rcx               # k
.Lk1_loop:
    cmpq %rbp, %rcx
    jg .Lend_k1

    # Load values
    movsd -8(%rsi), %xmm0       # left
    movsd (%rsi), %xmm1         # center
    movsd 8(%rsi), %xmm2        # right
    movsd (%rcx), %xmm3         # prev_i
    movsd (%r8), %xmm4          # next_i
    movsd (%r9), %xmm5          # prev_j
    movsd (%rbp), %xmm6         # next_j

    # sum = left+right+prev_i+next_i+prev_j+next_j
    addsd %xmm0, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6          # sum_all

    # 6*center
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7          # 6*center

    subsd %xmm7, %xmm6
    mulsd .L_scale(%rip), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, (%rdi)

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %r8
    addq $8, %r9
    addq $8, %rbp

    incq %rcx
    jmp .Lk1_loop

.Lend_k1:
    incq %rdx
    jmp .Lj1

.Lend_j1:
    incq %r9
    jmp .Li1

.Lend_i1:

    # ----- Sweep 2: A = f(B) - same but swap A/B -----
    # (I'll add this similarly)

    jmp .Ltloop

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 32
.L_scale:
    .double 0.125
