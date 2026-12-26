    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rsi, %rax
    imul %rsi, %rax           # rax = n*n
    mov %rax, %r8             # r8 = n*n (elements per plane)
    shl $3, %rax              # rax = n*n*8
    mov %rax, %r9             # r9 = plane_bytes

    mov %rsi, %r10
    sub $2, %r10              # r10 = n-2  (interior count per dim)

    lea (,%rsi,8), %r11       # r11 = n*8 (bytes per row)
    mov $8, %r14              # element size

    # step counter
    xor %ebp, %ebp

step_loop:
    mov %rdi, %rax
    add %rax, %rax            # 2*tsteps
    cmp %rax, %rbp
    jae .done

    # choose phase
    test $1, %rbp
    jnz .phase_B_to_A

.phase_A_to_B:
    mov %rdx, %rsi            # src = A
    mov %rcx, %rdi            # dst = B
    jmp .phase_common

.phase_B_to_A:
    mov %rcx, %rsi            # src = B
    mov %rdx, %rdi            # dst = A

.phase_common:
    # rsi=src, rdi=dst
    # starting pointer: r15 = src + n*n*8 + n*8 + 8  → (1,1,1)
    mov %r9, %r15
    add %r11, %r15
    add %r14, %r15
    add %rsi, %r15            # r15 = src + offset (1,1,1)

    xor %ebx, %ebx            # i index
outer_i:
    cmp %r10, %rbx
    jae .done_phase

    mov %r15, %r12            # save start of (i,1,1)

    xor %ecx, %ecx            # j index
middle_j:
    cmp %r10, %rcx
    jae .next_i

    xor %edx, %edx            # k index
inner_k:
    cmp %r10, %rdx
    jae .next_j

    # load current
    movsd (%r15), %xmm0

    # left/right
    movsd -8(%r15), %xmm1
    movsd 8(%r15), %xmm2
    addsd %xmm2, %xmm1        # left+right
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2        # 2*current
    subsd %xmm2, %xmm1        # left+right - 2*current

    # down/up (use r11 for +/- row_bytes)
    mov %r15, %rax
    sub %r11, %rax            # down address
    movsd (%rax), %xmm2
    mov %r15, %rax
    add %r11, %rax            # up address
    movsd (%rax), %xmm3
    addsd %xmm3, %xmm2        # down+up
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    subsd %xmm3, %xmm2        # down+up - 2*current
    addsd %xmm2, %xmm1

    # back/front (use 2*plane_bytes)
    mov %r9, %rax
    shl $1, %rax              # 2*plane_bytes
    mov %r15, %rcx
    sub %rax, %rcx            # back address
    movsd (%rcx), %xmm2
    mov %r15, %rcx
    add %rax, %rcx            # front address
    movsd (%rcx), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    # multiply by 0.125
    movsd .const_125(%rip), %xmm2
    mulsd %xmm2, %xmm1

    # add current
    addsd %xmm0, %xmm1

    # store to dst at same offset
    mov %r15, %rax
    sub %rsi, %rax            # offset
    movsd %xmm1, (%rdi,%rax)

    # advance k
    add %r14, %r15
    inc %rdx
    jmp inner_k

.next_j:
    # r15 currently at (i,j,n-1) → want (i,j+1,1)
    add %r11, %r15            # to (i,j+1,n-1)
    mov %r10, %rax
    shl $3, %rax              # (n-2)*8
    sub %rax, %r15            # to (i,j+1,1)
    inc %rcx
    jmp middle_j

.next_i:
    inc %rbx
    # r12 was start of (i,1,1); advance one plane and set k=1
    mov %r12, %r15
    add %r9, %r15             # + plane_bytes
    add %r14, %r15            # +8 to k=1
    jmp outer_i

.done_phase:
    inc %rbp
    jmp step_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.const_125:
    .double 0.125
.size heat3d, . - heat3d
