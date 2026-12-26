    .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # tsteps
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B
    leaq (,%rsi,8), %r14     # row_stride_bytes = n*8
    leaq -2(%rsi), %r15      # cnt = n-2

    # Load 0.2 into ymm15/xmm15
    movsd .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter_loop:
    # ============ B update (A -> B) ============
    # Row i = 1
    leaq (%r12,%r14), %r8    # A_i = A + stride
    movq %r12, %r9           # A_prev = A
    leaq (%r12,%r14,2), %r10 # A_next = A + 2*stride
    leaq (%r13,%r14), %r11   # B_i = B + stride
    movq %r15, %rcx          # row counter = cnt

.LB_row_loop:
    # ---- scalar j = 1 ----
    movsd 8(%r8), %xmm0      # A_i[1]
    movsd 0(%r8), %xmm1      # A_i[0]
    addsd %xmm1, %xmm0
    movsd 16(%r8), %xmm1     # A_i[2]
    addsd %xmm1, %xmm0
    movsd 8(%r9), %xmm1      # A_prev[1]
    addsd %xmm1, %xmm0
    movsd 8(%r10), %xmm1     # A_next[1]
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)     # B_i[1] = result

    # ---- setup remaining columns ----
    leaq 16(%r8), %r8        # A_i + 16  (j=2)
    leaq 16(%r9), %r9        # A_prev + 16
    leaq 16(%r10), %r10      # A_next + 16
    leaq 16(%r11), %r11      # B_i + 16

    # end_scalar = r8 + 8*(cnt-2)
    movq %r15, %rax
    subq $2, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rsi    # rsi = end_scalar

    # if cnt >= 5, process vectors
    movq %r15, %rax
    subq $5, %rax
    js .LB_skip_vector
    shlq $3, %rax
    leaq (%r8,%rax), %rdx    # rdx = end_vector

.LB_vector_loop:
    cmpq %rdx, %r8
    ja .LB_done_vector
    vmovupd (%r8), %ymm0
    vmovupd -8(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    jmp .LB_vector_loop
.LB_done_vector:

.LB_skip_vector:
    # scalar remainder
.LB_scalar_loop:
    cmpq %rsi, %r8
    ja .LB_done_scalar
    movsd (%r8), %xmm0
    movsd -8(%r8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r8), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r10), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11)
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    jmp .LB_scalar_loop
.LB_done_scalar:

    # next row
    addq %r14, %r8
    addq %r14, %r9
    addq %r14, %r10
    addq %r14, %r11
    decq %rcx
    jnz .LB_row_loop

    # ============ A update (B -> A) ============
    # Row i = 1
    leaq (%r13,%r14), %r8    # B_i = B + stride
    movq %r13, %r9           # B_prev = B
    leaq (%r13,%r14,2), %r10 # B_next = B + 2*stride
    leaq (%r12,%r14), %r11   # A_i = A + stride
    movq %r15, %rcx          # row counter

.LA_row_loop:
    # ---- scalar j = 1 ----
    movsd 8(%r8), %xmm0      # B_i[1]
    movsd 0(%r8), %xmm1      # B_i[0]
    addsd %xmm1, %xmm0
    movsd 16(%r8), %xmm1     # B_i[2]
    addsd %xmm1, %xmm0
    movsd 8(%r9), %xmm1      # B_prev[1]
    addsd %xmm1, %xmm0
    movsd 8(%r10), %xmm1     # B_next[1]
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)     # A_i[1] = result

    # ---- setup remaining columns ----
    leaq 16(%r8), %r8        # B_i + 16
    leaq 16(%r9), %r9        # B_prev + 16
    leaq 16(%r10), %r10      # B_next + 16
    leaq 16(%r11), %r11      # A_i + 16

    movq %r15, %rax
    subq $2, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rsi    # rsi = end_scalar

    movq %r15, %rax
    subq $5, %rax
    js .LA_skip_vector
    shlq $3, %rax
    leaq (%r8,%rax), %rdx    # rdx = end_vector

.LA_vector_loop:
    cmpq %rdx, %r8
    ja .LA_done_vector
    vmovupd (%r8), %ymm0
    vmovupd -8(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    jmp .LA_vector_loop
.LA_done_vector:

.LA_skip_vector:
    # scalar remainder
.LA_scalar_loop:
    cmpq %rsi, %r8
    ja .LA_done_scalar
    movsd (%r8), %xmm0
    movsd -8(%r8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r8), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r10), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11)
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    jmp .LA_scalar_loop
.LA_done_scalar:

    # next row
    addq %r14, %r8
    addq %r14, %r9
    addq %r14, %r10
    addq %r14, %r11
    decq %rcx
    jnz .LA_row_loop

    # outer loop
    decq %rbx
    jnz .Louter_loop

    # restore and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.LC0:
    .double 0.2

.size jacobi2d, .-jacobi2d
