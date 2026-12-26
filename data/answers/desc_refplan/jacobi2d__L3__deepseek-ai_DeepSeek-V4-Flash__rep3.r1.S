    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
point_two:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r13
    shl $1, %r13           # r13 = 2*tsteps

    mov %rsi, %r14         # r14 = n
    mov %rsi, %r15
    shl $3, %r15           # r15 = 8*n (row stride)

    # load 0.2 into ymm15
    vbroadcastsd point_two(%rip), %ymm15

    mov %rdx, %rbx         # rbx = source (A)
    mov %rcx, %r12         # r12 = dest (B)

    xor %r8d, %r8d         # r8 = outer loop counter

.outer_loop:
    cmp %r13, %r8
    jge .done_outer

    mov $1, %r9d           # r9 = row index i

.row_loop:
    lea -1(%r14), %eax     # n-1 (32-bit)
    cmp %r9d, %eax
    jle .half_step_done   # if i >= n-1, done rows

    # Compute row offsets
    mov %r9, %rax
    imul %r15, %rax        # rax = i * 8*n

    # up_ptr = src + (i-1)*8*n
    mov %rbx, %r10
    add %rax, %r10
    sub %r15, %r10         # up

    # cur_ptr = src + i*8*n
    mov %rbx, %r11
    add %rax, %r11         # cur

    # down_ptr = src + (i+1)*8*n
    mov %r11, %r13
    add %r15, %r13         # down

    # dest_row = dest + i*8*n
    mov %r12, %rcx
    add %rax, %rcx         # dest_row

    # Compute vector end: vec_end = 1 + ((n-2) & -4)
    lea -2(%r14), %rdx
    and $-4, %rdx
    inc %rdx
    mov %rdx, %rsi         # rsi = j start (also vector end)

    mov $1, %esi           # j = 1

    # Vector loop: while j < vec_end
    cmp %rdx, %rsi
    jge .scalar_loop

.vector_loop:
    vmovupd (%r11, %rsi, 8), %ymm0      # cur[j..j+3]
    vmovupd -8(%r11, %rsi, 8), %ymm1    # left
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r11, %rsi, 8), %ymm1     # right
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r10, %rsi, 8), %ymm1      # up
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13, %rsi, 8), %ymm1      # down
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx, %rsi, 8)

    add $4, %esi
    cmp %rdx, %rsi
    jl .vector_loop

.scalar_loop:
    lea -1(%r14), %eax     # n-1
    cmp %esi, %eax
    jle .row_done

.scalar_loop_inner:
    movsd (%r11, %rsi, 8), %xmm0
    addsd -8(%r11, %rsi, 8), %xmm0
    addsd 8(%r11, %rsi, 8), %xmm0
    addsd (%r10, %rsi, 8), %xmm0
    addsd (%r13, %rsi, 8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rcx, %rsi, 8)
    inc %esi
    lea -1(%r14), %eax
    cmp %esi, %eax
    jg .scalar_loop_inner

.row_done:
    inc %r9d
    jmp .row_loop

.half_step_done:
    # swap source and dest
    xchg %rbx, %r12
    inc %r8d
    jmp .outer_loop

.done_outer:
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d
