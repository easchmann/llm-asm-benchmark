    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)

mvt:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq %rdi, %r15            # r15 = n (loop bound)
    movq %r9, %r12             # r12 = current row pointer (init to A)
    shlq $3, %rdi              # rdi = n*8
    movq %rdi, %r13            # r13 = n*8 (row stride in bytes)
    xorl %r14d, %r14d          # r14 = row index r = 0

.Louter:
    cmpq %r15, %r14            # if (r >= n) exit
    jge .Ldone

    # ---- Compute s1 = dot(row_r, y_1) ----
    movq %r12, %r11            # r11 = A_row
    movq %rcx, %rbx            # rbx = y_1 pointer
    xorl %r10d, %r10d          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator = 0

    # Check if we can use vectorized dot product (n >= 4)
    movq %r15, %rax
    subq $4, %rax
    js .Ldot_tail_start        # if n < 4, skip vector loop
    movq %rax, %r9             # r9 = n - 4 (limit for vector loop)

.Ldot_vec:
    cmpq %r9, %r10
    jg .Ldot_vec_done
    vmovupd (%r11), %ymm1      # A_row[j..j+3]
    vmovupd (%rbx), %ymm2      # y_1[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1 # A * y_1
    vaddpd %ymm1, %ymm0, %ymm0 # accumulate
    addq $32, %r11
    addq $32, %rbx
    addq $4, %r10
    jmp .Ldot_vec

.Ldot_vec_done:
    # Horizontal sum of ymm0 to scalar in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0

.Ldot_tail_start:
    # Scalar tail for dot product
    cmpq %r15, %r10
    jge .Ldot_tail_done
.Ldot_tail:
    vmovsd (%r11), %xmm1       # A_row[j]
    vmovsd (%rbx), %xmm2       # y_1[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0 # add to s1
    addq $8, %r11
    addq $8, %rbx
    addq $1, %r10
    cmpq %r15, %r10
    jl .Ldot_tail
.Ldot_tail_done:

    # Update x1[r] += s1
    movq %r14, %rax
    shlq $3, %rax              # r * 8
    movq %rsi, %rdi
    addq %rax, %rdi            # &x1[r]
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0 # x1[r] + s1
    vmovsd %xmm0, (%rdi)

    # ---- Update x2 += y_2[r] * row_r^T ----
    # factor = y_2[r]
    movq %r8, %rax
    movq %r14, %rdi
    shlq $3, %rdi
    addq %rdi, %rax            # &y_2[r]
    vmovsd (%rax), %xmm6       # factor (scalar)
    vbroadcastsd %xmm6, %ymm7  # ymm7 = [factor, factor, factor, factor]

    # Set up pointers
    movq %r12, %r11            # A_row
    movq %rdx, %rbx            # x2 pointer
    xorl %r10d, %r10d          # j = 0

    # Vectorized update if n >= 4
    movq %r15, %rax
    subq $4, %rax
    js .Lx2_tail_start
    movq %rax, %r9

.Lx2_vec:
    cmpq %r9, %r10
    jg .Lx2_vec_done
    vmovupd (%r11), %ymm1      # A_row[j..j+3]
    vmovupd (%rbx), %ymm2      # x2[j..j+3]
    vmulpd %ymm7, %ymm1, %ymm1 # factor * A
    vaddpd %ymm2, %ymm1, %ymm1 # x2 + factor*A
    vmovupd %ymm1, (%rbx)
    addq $32, %r11
    addq $32, %rbx
    addq $4, %r10
    jmp .Lx2_vec

.Lx2_vec_done:
.Lx2_tail_start:
    # Scalar tail for x2 update
    cmpq %r15, %r10
    jge .Lx2_tail_done
.Lx2_tail:
    vmovsd (%r11), %xmm1       # A_row[j]
    vmulsd %xmm6, %xmm1, %xmm1 # factor * A
    vmovsd (%rbx), %xmm2       # x2[j]
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx)
    addq $8, %r11
    addq $8, %rbx
    addq $1, %r10
    cmpq %r15, %r10
    jl .Lx2_tail
.Lx2_tail_done:

    # Move to next row
    addq $1, %r14
    addq %r13, %r12            # row pointer += n*8
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mvt, .-mvt
