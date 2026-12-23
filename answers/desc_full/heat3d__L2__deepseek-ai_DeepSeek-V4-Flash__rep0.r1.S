    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We'll keep:
    #   r8  = n*n (elements per plane)
    #   r9  = n*n*8 (bytes per plane)
    #   r10 = n-2 (interior count per dimension)
    #   r11 = n*8 (bytes per row)
    #   r12 = 2*n*8
    #   r13 = 2*plane_bytes
    #   r14 = 8 (element size)
    #   r15 = pointer to current element

    # Compute n*n and plane bytes
    mov %rsi, %rax
    imul %rsi, %rax           # rax = n*n
    mov %rax, %r8             # r8 = n*n
    shl $3, %rax              # rax = n*n*8
    mov %rax, %r9             # r9 = plane_bytes

    # r10 = n-2
    mov %rsi, %r10
    sub $2, %r10

    # r11 = n*8
    lea (,%rsi,8), %r11
    lea (%r11,%r11), %r12     # r12 = 2*n*8

    # r13 = 2*plane_bytes
    lea (%r9,%r9), %r13

    # r14 = 8 (constant)
    mov $8, %r14

    # rbp = step counter (0 .. 2*tsteps-1)
    xor %ebp, %ebp

step_loop:
    # Check if done: if rbp >= 2*tsteps, exit
    mov %rdi, %rax            # rax = tsteps
    add %rax, %rax            # rax = 2*tsteps
    cmp %rax, %rbp
    jae .done

    # Determine phase: even steps A->B, odd steps B->A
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
    # rsi = src base, rdi = dst base
    # Compute start of interior: src + n*n*8 + n*8 + 8
    mov %r9, %r15
    add %r11, %r15
    add %r14, %r15
    add %rsi, %r15            # r15 = pointer to (1,1,1) in src

    # Outer loop over i (0..n-3)
    xor %ebx, %ebx            # i index
outer_i:
    cmp %r10, %rbx
    jae .done_phase

    # Save pointer to start of current i plane
    mov %r15, %r12            # r12 = start of (i,1,1)

    # Middle loop over j (0..n-3)
    xor %ecx, %ecx            # j index
middle_j:
    cmp %r10, %rcx
    jae .next_i

    # r15 points to (i, 1+j, 1)
    # Inner loop over k (0..n-3) scalar
    xor %edx, %edx            # k index (0..n-3)
inner_k:
    cmp %r10, %rdx
    jae .next_j

    # Compute addresses for stencil:
    # current = r15
    # left (k-1) = r15 - 8
    # right (k+1) = r15 + 8
    # down (j-1) = r15 - n*8
    # up   (j+1) = r15 + n*8
    # back (i-1) = r15 - plane_bytes
    # front(i+1) = r15 + plane_bytes

    # Load current value
    movsd (%r15), %xmm0       # xmm0 = A[i][j][k]

    # Left and right
    movsd -8(%r15), %xmm1
    movsd 8(%r15), %xmm2
    addsd %xmm2, %xmm1        # xmm1 = left+right
    movsd %xmm0, %xmm2
    addsd %xmm0, %xmm2        # xmm2 = 2*current
    subsd %xmm2, %xmm1        # xmm1 = left+right - 2*current

    # Down and up
    movsd -%r11(%r15), %xmm2
    movsd (%r15,%r11), %xmm3
    addsd %xmm3, %xmm2        # xmm2 = down+up
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3        # xmm3 = 2*current
    subsd %xmm3, %xmm2        # xmm2 = down+up - 2*current
    addsd %xmm2, %xmm1        # xmm1 += (down+up - 2*current)

    # Back and front
    movsd -%r9(%r15), %xmm2
    movsd (%r15,%r9), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1        # xmm1 = total laplacian

    # Multiply by 0.125
    movsd .const_125(%rip), %xmm2
    mulsd %xmm2, %xmm1

    # Add current
    addsd %xmm0, %xmm1        # xmm1 = new value

    # Store to dest: dst base + offset (same index)
    # offset = r15 - src_base
    mov %r15, %rax
    sub %rsi, %rax            # rax = byte offset
    movsd %xmm1, (%rdi,%rax)

    # Increment k
    add %r14, %r15            # r15 += 8
    inc %rdx
    jmp inner_k

.next_j:
    # Move to next j: r15 += n*8 (skip k loop already advanced past end, so add n*8 - interior_count*8)
    # Actually we need to reset k pointer to start of next row.
    # At end of inner_k, r15 points to (i,j+1,0) (one past last interior k).
    # We want (i,j+1,1), so we subtract 8*(n-2) then add n*8? Better: recompute.
    # Simpler: add n*8 to r15 but we are already at (i,j+1,n-2+1) = (i,j+1,n-1).
    # To get to (i,j+1,1) we need to subtract (n-2)*8 and add 8, i.e., subtract (n-3)*8.
    # But easier: recompute from base.
    # We'll just add n*8 and then subtract (n-2)*8 and add 8? That's messy.
    # Instead, after inner loop, we can recompute r15 as r12 + (j+1)*n*8 + 8 (start of next row)
    # r12 = start of (i,1,1)
    # So new r15 = r12 + (rcx+1)*n*8 + 8
    add $1, %rcx
    mov %rcx, %rax
    imul %r11, %rax           # rax = (j+1)*n*8
    mov %r12, %r15
    add %rax, %r15
    add %r14, %r15            # +8
    jmp middle_j

.next_i:
    # Move to next i: r15 = r12 + plane_bytes + 8 (since r12 was (i,1,1), next i has +plane_bytes)
    add $1, %rbx
    mov %r12, %r15
    add %r9, %r15
    add %r14, %r15            # +8 to get to (i+1,1,1)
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
.size heat3d, .-heat3d
