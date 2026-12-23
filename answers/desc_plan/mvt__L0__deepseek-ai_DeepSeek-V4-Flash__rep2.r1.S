.section .text
.globl mvt

mvt:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    mov %rdi, %r12          # n
    mov %rsi, %r13          # x1
    mov %rdx, %r14          # x2
    mov %rcx, %r15          # y_1
    mov %r8, %rbx           # y_2
    mov %r9, %rbp           # A

    # ---------- First loop: x1 += A * y_1 ----------
    xor %r10, %r10          # i = 0
.L1_outer:
    cmp %r12, %r10
    jge .L1_done

    # Compute row_start = A + i*n*8
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%rbp,%rax), %r11   # r11 = row pointer (j=0)

    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0

    # Vector inner loop: j = 0 .. n-8 step 8
    mov %r12, %rcx
    sub $8, %rcx
    jl .L1_tail              # if n < 8, skip vector loop

    xor %rax, %rax           # j = 0
.L1_vector:
    vmovupd (%r11,%rax,8), %ymm1     # A[i*n + j]
    vmovupd (%r15,%rax,8), %ymm0     # y_1[j]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # acc += A*y

    add $8, %rax
    cmp %rcx, %rax
    jle .L1_vector

    # Add accumulator to x1[i]
    vmovupd (%r13,%r10,8), %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)

    # Scalar tail for n%8 != 0
    mov %r12, %rcx
    and $7, %rcx
    jz .L1_next

    # tail start index = n - rcx  (or n - (n%8))
    mov %r12, %rax
    sub %rcx, %rax
.L1_tail_loop:
    # acc = 0
    vxorpd %xmm2, %xmm2, %xmm2
    # for scalar tail we need: for k from rax to n-1: acc += A[i*n+k]*y_1[k]
    mov %rax, %rdi
    imul %r12, %rdi
    lea (%rbp,%rdi,8), %rsi   # row base
    mov %rax, %rdx            # k
    mov %rcx, %r8             # remaining count
.L1_tail_inner:
    movsd (%rsi,%rdx,8), %xmm0
    movsd (%r15,%rdx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    inc %rdx
    dec %r8
    jnz .L1_tail_inner

    # add scalar acc to x1[i]
    movsd (%r13,%r10,8), %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r13,%r10,8)

.L1_next:
    inc %r10
    jmp .L1_outer

.L1_done:

    # ---------- Second loop: x2 += A^T * y_2 ----------
    # Strategy: outer over rows j, inner over columns i (vector 8)
    # accumulator for x2 (8-wide) per ic
    xor %r10, %r10          # j = 0
.L2_outer:
    cmp %r12, %r10
    jge .L2_done

    # scalar y_2[j]
    movsd (%rbx,%r10,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # row_start = A + j*n*8
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%rbp,%rax), %r11    # row base for j

    # vector loop over i: 0..n-8 step 8
    mov %r12, %rcx
    sub $8, %rcx
    jl .L2_tail

    xor %rax, %rax           # i = 0
.L2_vector:
    vmovupd (%r11,%rax,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)

    add $8, %rax
    cmp %rcx, %rax
    jle .L2_vector

.L2_tail:
    # scalar tail
    mov %r12, %rcx
    and $7, %rcx
    jz .L2_next
    mov %r12, %rax
    sub %rcx, %rax           # start index
.L2_tail_loop:
    # acc = 0
    vxorpd %xmm2, %xmm2, %xmm2
    # for k from rax to n-1: acc += A[k*n + j] * y_2[k]
    mov %rax, %rdi
    imul %r12, %rdi
    lea (%rbp,%rdi,8), %rsi   # row k base
    mov %rax, %rdx            # k
    mov %rcx, %r8             # count
.L2_tail_inner:
    # A[k*n + j] = *(rsi + j*8)
    movsd (%rsi,%r10,8), %xmm0
    movsd (%rbx,%rdx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    inc %rdx
    dec %r8
    jnz .L2_tail_inner

    # add to x2[rax]
    movsd (%r14,%rax,8), %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rax,8)

.L2_next:
    inc %r10
    jmp .L2_outer

.L2_done:

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .note.GNU-stack,"",@progbits
