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
    sub $8, %rsp           # align stack to 16 bytes

    # rdi = tsteps -> becomes 2*tsteps in r13
    mov %rdi, %r13
    shl $1, %r13           # r13 = 2*tsteps

    # rsi = n, keep in r14
    mov %rsi, %r14

    # row_stride = 8*n in r15
    lea (%rsi, %rsi, 8), %rax   # 9*n
    shl $3, %rax                # 72*n? Not needed, just use imul
    mov %rsi, %r15
    shl $3, %r15                # r15 = 8*n

    # load 0.2 into ymm15
    vbroadcastsd point_two(%rip), %ymm15

    # main loop counter in rdi (outer)
    xor %edi, %edi
outer_loop:
    cmp %r13, %rdi
    jge .Ldone

    # source in rdx, dest in rcx
    # row pointers: 
    #   up_ptr   = source + 8*n (row 1 - 1 = row 0)
    #   cur_ptr  = source + 16*n (row 1)
    #   down_ptr = source + 24*n (row 1 + 1 = row 2)
    #   dest_ptr = dest + 8*n (row 1 of dest)
    mov %rdx, %rax
    add %r15, %rax             # rax = source + 8*n (up)
    mov %rax, %rbx            # rbx = up_ptr

    mov %rbx, %r12
    add %r15, %r12             # r12 = source + 16*n (cur)

    mov %r12, %r13
    add %r15, %r13             # r13 from this point? Let's use r13 as down? Wait r13 is used for outer counter. Need another register.

    # Actually we still have r13 = 2*tsteps, need to preserve. We have r14 = n.
    # Let's use r8, r9, r10, r11 as temporaries for row pointers.
    # Use r8 for i counter, r9 for j, r10 = up, r11 = cur, r12 = down, r13 = dest row.

    # But r12 was callee-saved, we pushed it, so we can use r12.
    # We already pushed r12, r13, r14, r15. So we can modify r13 now,
    # but we need it for outer loop. Let's store outer counter in rdi (already)?
    # Wait, rdi is the function arg tsteps, but we've used it. Let's keep outer counter in r8.
    # Actually we have rdi free for outer counter. Let's keep it simple:
    # Use rdi as outer counter (2*tsteps), r8 = row index, r9 = column index,
    # r10 = up, r11 = cur, r12 = down, r13 = dest_row.

    # Set outer counter to 0
    xor %r8d, %r8d    # but we need rdi for something else? We'll use r8.

    # Actually let's reorganize. Plan says: rdi becomes 2*tsteps half-steps;
    # rdx = source, rcx = dest.
    # We'll use rdi as outer counter, incrementing by 1 each iteration.
    # Let's just use rdi.

    # But rdi was used to compute. Let's recompute:
    mov %r13, %rdi   # r13 = 2*tsteps, put into rdi
    xor %r8d, %r8d   # outer loop counter in r8

.Linner_loop_di:
    # At this point: rdx = source, rcx = dest
    # rbx points to up (row i-1), r12 points to cur (row i), 
    # ??? need down pointer.
    # We'll set up per row inside row loop.

    # For each half-step:
    #   row i from 1 to n-2
    #   pointers:
    #     up_ptr = source + 8*n*(i-1)? Actually for row i:
    #       up = source + 8*n*(i-1)
    #       cur = source + 8*n*i
    #       down = source + 8*n*(i+1)
    #       dest_row = dest + 8*n*i

    mov $1, %r9d       # i = 1

.row_loop:
    cmp %r14, %r9d      # compare i with n
    jge .next_half_step # if i >= n, done rows (i from 1 to n-2, but we check i < n-1)

    # Compute indices
    mov %r9, %rax
    imul %r15, %rax      # rax = i * 8*n
    # up = source + rax - 8*n? Actually up = source + (i-1)*8*n = source + rax - 8*n
    # cur = source + rax
    # down = source + rax + 8*n
    # dest = dest + rax

    # Set pointers
    mov %rdx, %r10       # r10 = source
    add %rax, %r10       # r10 = source + i*8*n = cur
    sub %r15, %r10       # r10 = source + (i-1)*8*n = up
    mov %r10, %rbx       # up in rbx

    mov %rdx, %r11       # r11 = source
    add %rax, %r11       # r11 = source + i*8*n = cur
    # cur in r11

    mov %r11, %r12
    add %r15, %r12       # r12 = source + (i+1)*8*n = down

    mov %rcx, %r13       # r13 = dest
    add %rax, %r13       # r13 = dest + i*8*n

    # Compute vector end: jend = 1 + ((n-2) & -4)
    lea -2(%r14), %rdx   # n-2
    and $-4, %rdx        # (n-2) & -4
    inc %rdx             # +1
    mov %rdx, %r14_ve? 
    # We'll keep rax = vector end. Let's compute into rax.
    mov %rdx, %rax

    # Column loop: j from 1 to vector_end-1 (step 4)
    mov $1, %r9d         # j = 1

    # vector loop
    cmp %rax, %r9d
    jge .scalar_loop

.vector_loop:
    # Load 4 doubles from cur at j
    vmovupd (%r11, %r9, 8), %ymm0   # cur[j..j+3]
    # left: cur[j-1]
    vmovupd -8(%r11, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0      # sum = cur + left

    # right: cur[j+1]
    vmovupd 8(%r11, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0      # sum += right

    # up: up[j]
    vmovupd (%rbx, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0      # sum += up

    # down: down[j]
    vmovupd (%r12, %r9, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0      # sum += down

    # multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0

    # store to dest[j]
    vmovupd %ymm0, (%r13, %r9, 8)

    # j += 4
    add $4, %r9d
    cmp %rax, %r9d
    jl .vector_loop

.scalar_loop:
    # scalar part: j from current to n-2 (since j < n-1)
    mov %r9, %r9d
    lea -1(%r14), %rdx   # n-1
    cmp %r9d, %edx
    jle .finish_row       # if j >= n-1, done

.scalar_loop_inner:
    # compute single element
    # sum = cur[j] + cur[j-1] + cur[j+1] + up[j] + down[j]
    movsd (%r11, %r9, 8), %xmm0
    addsd -8(%r11, %r9, 8), %xmm0
    addsd 8(%r11, %r9, 8), %xmm0
    addsd (%rbx, %r9, 8), %xmm0
    addsd (%r12, %r9, 8), %xmm0
    mulsd %xmm15, %xmm0   # multiply by 0.2 (only low double of xmm15)

    movsd %xmm0, (%r13, %r9, 8)

    inc %r9d
    lea -1(%r14), %rdx   # n-1
    cmp %r9d, %edx
    jg .scalar_loop_inner

.finish_row:
    # Advance to next row: i++
    inc %r8d   # but r8 is used for outer counter! We need another register.
    # Actually we used r8 for outer loop counter. Let's use r9 for i instead.
    # Let's fix: I used r9 for j, but also for i earlier. Need to separate.
    # Let's use r9 for i (row index), r10 for j? But we need r10 as pointer.
    # Better: use r8 for outer, r9 for i, r10 for j, r11 for cur pointer etc.

    # I'll restructure.
    # So at .row_loop: r9 is row index i (1 to n-2)
    # Inside, we set r10 = up, r11 = cur, r12 = down, r13 = dest_row.
    # For column loop, use r9 as j? No, r9 is still i. Use another register.
    # Let's use r9 = i, and use r10 = up, r11 = cur, r12 = down, r13 = dest_row.
    # For j, use r14? But r14 holds n, can't.
    # Use r8 for outer loop counter, r9 for i, use r14 temporarily? Better: use r15 for j? But r15 holds 8*n.
    # Actually we have many registers: we pushed r13, r14, r15. We can use them.
    # Let's reassign: 
    #   r8  = outer loop counter (number of half-steps done)
    #   r9  = row index i
    #   r10 = up pointer
    #   r11 = cur pointer
    #   r12 = down pointer
    #   r13 = dest_row pointer
    #   r14 = n (keep)
    #   r15 = 8*n (keep)
    #   For column index j, we can use eax (rax) 
    #   But rax is used for vector end. Better use rcx? But rcx is dest base.
    #   We can use rsi? But rsi was original n, can use.
    #   Actually we have rsi free after entry, but we should preserve? System V says rsi is not callee-saved, so we can clobber.
    #   Let's use rsi for column index j.

    # I need to rewrite the code. This is getting messy. Let me start over.

    # Let's write a clean version.

# Clean version starts here
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We'll keep:
    #   rbx = source pointer (A or B, swapped)
    #   r12 = dest pointer
    #   r13 = 2*tsteps (outer counter)
    #   r14 = n
    #   r15 = 8*n (row stride)
    #   r8  = current half-step counter (0 to 2*tsteps - 1)
    #   r9  = row index i
    #   r10 = up pointer
    #   r11 = cur pointer (source row i)
    #   r12 = down pointer (but also dest base, need separate)
    #   Actually use r12 = dest pointer (base of dest array)
    #   r12 = dest base, r13 = down pointer? 
    # Let's do:
    #   rbx = source base (rdx)
    #   r12 = dest base (rcx)
    #   r13 = 2*tsteps
    #   r14 = n
    #   r15 = 8*n
    #   r8  = outer counter (0..2*tsteps-1)
    #   r9  = row index i
    #   r10 = up_ptr
    #   r11 = cur_ptr
    #   r12 (dest base) we keep, but we need a temp for dest row pointer.
    #   r13 used for dest row pointer temporarily.
    #   r14 = n, r15 = 8*n
    #   rsi = column index j

    mov %rdi, %r13
    shl $1, %r13           # r13 = 2*tsteps

    mov %rsi, %r14
    mov %rsi, %r15
    shl $3, %r15           # r15 = 8*n

    # load 0.2 to ymm15, and xmm15 low double
    vbroadcastsd point_two(%rip), %ymm15

    xor %r8d, %r8d         # outer counter = 0
    mov %rdx, %rbx         # source = A
    mov %rcx, %r12         # dest = B

.outer:
    cmp %r13, %r8
    jge .done_outer

    # For each half-step, iterate rows i = 1 to n-2
    mov $1, %r9d           # i = 1

.row_loop:
    lea -1(%r14), %eax     # n-1 as 32-bit
    cmp %r9d, %eax
    jle .half_step_done    # if i >= n-1, done

    # Set up pointers for this row
    mov %r9, %rax
    imul %r15, %rax        # rax = i * 8*n

    # up_ptr = src + (i-1)*8*n = rbx + rax - r15
    mov %rbx, %r10
    add %rax, %r10
    sub %r15, %r10         # up

    # cur_ptr = src + i*8*n
    mov %rbx, %r11
    add %rax, %r11         # cur

    # down_ptr = src + (i+1)*8*n = cur + r15
    mov %r11, %r13
    add %r15, %r13         # down

    # dest_row = dest + i*8*n
    mov %r12, %r14_temp? -- can't, r14 is n.
    # Use rsi? But rsi will be used for j. 
    # We need a register for dest_row. We can use rdx (original src) or rcx.

    # Since we've already stored source in rbx, and dest in r12,
    # we can use rcx as dest_row temp? But rcx was original dest, which is in r12.
    # We can use rcx as temp.
    mov %r12, %rcx
    add %rax, %rcx         # dest_row = dest + i*8*n

    # Vector part: compute vector end
    lea -2(%r14), %rdx     # n-2
    and $-4, %rdx          # (n-2) & -4
    inc %rdx               # +1
    mov %rdx, %rsi? We need j from 1 to rax.

    # Let's use rsi as column index j.
    mov $1, %esi           # j = 1

    # vector loop
    cmp %rdx, %rsi
    jge .scalar_loop

.vector_loop:
    # Load cur[j..j+3]
    vmovupd (%r11, %rsi, 8), %ymm0
    # left: cur[j-1]
    vmovupd -8(%r11, %rsi, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # right: cur[j+1]
    vmovupd 8(%r11, %rsi, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # up[j]
    vmovupd (%r10, %rsi, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # down[j]
    vmovupd (%r13, %rsi, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # multiply
    vmulpd %ymm15, %ymm0, %ymm0
    # store
    vmovupd %ymm0, (%rcx, %rsi, 8)

    add $4, %esi
    cmp %rdx, %rsi
    jl .vector_loop

.scalar_loop:
    # now j = rsi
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
    # advance to next row
    inc %r9d
    jmp .row_loop

.half_step_done:
    # swap source and dest
    xchg %rbx, %r12
    # increment outer counter
    inc %r8d
    jmp .outer

.done_outer:
    # restore registers
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d
