.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Check if n <= 2: no interior elements (though n >= 3 expected)
    cmp $3, %rsi
    jl .Lreturn

    # r8 = n - 2 (number of interior rows/columns)
    lea -2(%rsi), %r8
    # r9 = row_stride = n * 8
    lea (,%rsi,8), %r9

    # Load constant 0.2 into xmm5 (scalar) and broadcast into ymm5 (vector)
    mov $0x3FC999999999999A, %rax    # 0.2 in IEEE double
    movq %rax, %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Outer loop over tsteps
    xor %r10, %r10          # r10 = t = 0
.Louter:
    cmp %rdi, %r10
    jge .Ldone

    # --- First inner loop: A -> B ---
    mov $1, %r11            # i = 1
.Lrow_AB:
    cmp %r8, %r11
    jg .Lrow_AB_done       # if i > n-2, exit row loop

    # Compute row pointers for A (source) and B (destination)
    mov %r11, %rax
    imul %r9, %rax
    mov %rdx, %r12
    add %rax, %r12         # r12 = &A[i][0]
    mov %r12, %r13
    sub %r9, %r13          # r13 = &A[i-1][0]
    mov %r12, %r14
    add %r9, %r14          # r14 = &A[i+1][0]
    mov %rcx, %r15
    add %rax, %r15         # r15 = &B[i][0]

    # Vector loop: process 4 interior elements at a time
    # We need to process columns j=1 to n-2, so we process from column 1
    # and use offsets -8, 0, +8 for left/center/right, and stride 32 bytes per iteration
    mov %r8, %rax
    shr $2, %rax           # vec_count = (n-2)/4
    mov %rax, %rbx
    test %rbx, %rbx
    jz .Lvec_after_AB

    # Set initial pointers to column 1 (offset 0 from row start)
    # r12 points to &A[i][0], so add 8 to get &A[i][1]
    add $8, %r12
    add $8, %r13
    add $8, %r14
    add $8, %r15

.Lvec_AB:
    vmovupd (%r12), %ymm0    # center: A[i][j..j+3]
    vmovupd -8(%r12), %ymm1  # left:   A[i][j-1..j+2]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r12), %ymm1   # right:  A[i][j+1..j+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13), %ymm1    # up:     A[i-1][j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r14), %ymm1    # down:   A[i+1][j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r15)    # store to B[i][j..j+3]

    add $32, %r12
    add $32, %r13
    add $32, %r14
    add $32, %r15
    dec %rbx
    jnz .Lvec_AB

.Lvec_after_AB:
    # Reset pointers to original row start for scalar remainder
    # r12 currently at the end of vector processing, we need to adjust for remainder
    # But first, let's compute remainder count
    mov %r8, %rax
    and $3, %rax           # remainder = (n-2) % 4
    mov %rax, %rbx
    test %rbx, %rbx
    jz .Lrow_AB_done       # no remainder, go to next row

    # If there is a remainder, pointers need to be at the correct position
    # r12 is currently at position after vector processing
    # For vector processing we processed 4*vec_count elements, but we started at column 1
    # So we're at column 1 + 4*vec_count
    # We need to process the remaining elements from there
    # r12 already points to the next element to process, so just use it directly

.Lrem_AB:
    movsd (%r12), %xmm0    # center
    movsd -8(%r12), %xmm1  # left
    addsd %xmm1, %xmm0
    movsd 8(%r12), %xmm1   # right
    addsd %xmm1, %xmm0
    movsd (%r13), %xmm1    # up
    addsd %xmm1, %xmm0
    movsd (%r14), %xmm1    # down
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0     # multiply by 0.2
    movsd %xmm0, (%r15)    # store to B

    add $8, %r12
    add $8, %r13
    add $8, %r14
    add $8, %r15
    dec %rbx
    jnz .Lrem_AB

.Lrow_AB_done:
    inc %r11
    jmp .Lrow_AB

.Lrow_BA_start:
    # --- Second inner loop: B -> A ---
    mov $1, %r11            # i = 1
.Lrow_BA:
    cmp %r8, %r11
    jg .Lrow_BA_done

    # Compute row pointers for B (source) and A (destination)
    mov %r11, %rax
    imul %r9, %rax
    mov %rcx, %r12
    add %rax, %r12         # r12 = &B[i][0]
    mov %r12, %r13
    sub %r9, %r13          # r13 = &B[i-1][0]
    mov %r12, %r14
    add %r9, %r14          # r14 = &B[i+1][0]
    mov %rdx, %r15
    add %rax, %r15         # r15 = &A[i][0]

    # Vector loop
    mov %r8, %rax
    shr $2, %rax
    mov %rax, %rbx
    test %rbx, %rbx
    jz .Lvec_after_BA

    # Set initial pointers to column 1
    add $8, %r12
    add $8, %r13
    add $8, %r14
    add $8, %r15

.Lvec_BA:
    vmovupd (%r12), %ymm0    # center: B[i][j..j+3]
    vmovupd -8(%r12), %ymm1  # left
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r12), %ymm1   # right
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13), %ymm1    # up
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r14), %ymm1    # down
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r15)    # store to A[i][j..j+3]

    add $32, %r12
    add $32, %r13
    add $32, %r14
    add $32, %r15
    dec %rbx
    jnz .Lvec_BA

.Lvec_after_BA:
    # Scalar remainder
    mov %r8, %rax
    and $3, %rax
    mov %rax, %rbx
    test %rbx, %rbx
    jz .Lrow_BA_done

.Lrem_BA:
    movsd (%r12), %xmm0    # center
    movsd -8(%r12), %xmm1  # left
    addsd %xmm1, %xmm0
    movsd 8(%r12), %xmm1   # right
    addsd %xmm1, %xmm0
    movsd (%r13), %xmm1    # up
    addsd %xmm1, %xmm0
    movsd (%r14), %xmm1    # down
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r15)

    add $8, %r12
    add $8, %r13
    add $8, %r14
    add $8, %r15
    dec %rbx
    jnz .Lrem_BA

.Lrow_BA_done:
    inc %r11
    jmp .Lrow_BA

.Lrow_AB_to_BA:
    # After finishing all rows for A->B, move to B->A
    jmp .Lrow_BA_start

.Lrow_BA_complete:
    inc %r10
    jmp .Louter

.Ldone:
.Lreturn:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
