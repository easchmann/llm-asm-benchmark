.globl gemver
.text

gemver:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # A
    mov %rdx, %r13          # u1
    mov %rcx, %r14          # v1
    mov %r8,  %r15          # u2
    # r9 = v2 (keep in r9)
    
    # Load stack args (note: after 5 pushes, need to adjust offset)
    mov 40(%rsp), %rax      # w  (8*5 = 40 bytes of pushes, but original at 8)
    mov 48(%rsp), %rcx      # x  (16)  
    mov 56(%rsp), %rdx      # y  (24)
    mov 64(%rsp), %rsi      # z  (32)

    # Save pointers in callee-saved registers
    mov %rax, %r10          # w in r10
    mov %rcx, %r11          # x in r11
    # rdx = y, rsi = z (keep these)

    # ------------------------------------------------------------
    # Stage 1: Update A
    # for i in [0, n):
    #   u1v = u1[i], u2v = u2[i]
    #   for j in [0, n):
    #       A[i*n+j] += u1v * v1[j] + u2v * v2[j]
    # ------------------------------------------------------------
    xor %r8, %r8            # i = 0
.L1_outer:
    cmp %rbx, %r8
    jge .L1_done

    # Load u1[i], u2[i] and broadcast
    movsd (%r13,%r8,8), %xmm2   # u1[i]
    movsd (%r15,%r8,8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    # Row base = A + i*n*8
    mov %r8, %rax
    imul %rbx, %rax
    lea (%r12,%rax,8), %rax     # row_ptr

    # Inner loop - process 4 elements at a time if n >= 4
    xor %rcx, %rcx              # j = 0
    mov %rbx, %rdi
    sub $4, %rdi
    jl .L1_scalar              # if n < 4, go scalar

.L1_vec:
    cmp %rcx, %rbx
    jle .L1_rem_start          # if j >= n, done with vector loop
    
    # Check if we have at least 4 elements remaining
    mov %rbx, %rdi
    sub %rcx, %rdi
    cmp $4, %rdi
    jl .L1_scalar_loop         # if less than 4 left, go scalar
    
    # Process 4 elements
    vmovupd (%r14,%rcx,8), %ymm4   # v1[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5    # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm6, %ymm7, %ymm6
    vmovupd (%rax,%rcx,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rax,%rcx,8)
    add $4, %rcx
    jmp .L1_vec

.L1_scalar_loop:
    # Scalar remainder
    jmp .L1_scalar_entry

.L1_rem_start:
    # Check remainder
    mov %rbx, %rdi
    and $3, %rdi
    test %rdi, %rdi
    jz .L1_done_row
    jmp .L1_scalar_entry

.L1_scalar:
    # n < 4, start directly
    xor %rcx, %rcx
.L1_scalar_entry:
    cmp %rbx, %rcx
    jge .L1_done_row
    movsd (%r14,%rcx,8), %xmm4   # v1[j]
    movsd (%r9,%rcx,8), %xmm5    # v2[j]
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    addsd (%rax,%rcx,8), %xmm5
    movsd %xmm5, (%rax,%rcx,8)
    inc %rcx
    jmp .L1_scalar_entry

.L1_done_row:
    inc %r8
    jmp .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Stage 2: Update x += beta * (A^T * y)
    # for i in [0, n):
    #   s = sum_j A[j*n+i] * y[j]
    #   x[i] += beta * s
    # ------------------------------------------------------------
    xor %r8, %r8            # i = 0
.L2_outer:
    cmp %rbx, %r8
    jge .L2_done

    # Column pointer for column i
    lea (%r12,%r8,8), %rax    # col_ptr = A + i*8

    # Accumulator
    xorpd %xmm4, %xmm4
    
    # Inner loop over j
    xor %rcx, %rcx          # j = 0
.L2_inner:
    cmp %rbx, %rcx
    jge .L2_end_inner
    # A[j*n + i] = col_ptr + j*n*8
    mov %rcx, %rsi
    imul %rbx, %rsi
    lea (%rax,%rsi,8), %rsi
    movsd (%rsi), %xmm5
    mulsd (%rdx,%rcx,8), %xmm5   # * y[j] (rdx still = y)
    addsd %xmm5, %xmm4
    inc %rcx
    jmp .L2_inner
.L2_end_inner:
    # x[i] += beta * s
    mulsd %xmm1, %xmm4
    addsd (%r11,%r8,8), %xmm4    # r11 = x
    movsd %xmm4, (%r11,%r8,8)
    inc %r8
    jmp .L2_outer
.L2_done:

    # ------------------------------------------------------------
    # Stage 3: x[i] += z[i]
    # ------------------------------------------------------------
    xor %r8, %r8
.L3_loop:
    cmp %rbx, %r8
    jge .L3_done
    movsd (%rsi,%r8,8), %xmm2
    addsd (%r11,%r8,8), %xmm2
    movsd %xmm2, (%r11,%r8,8)
    inc %r8
    jmp .L3_loop
.L3_done:

    # ------------------------------------------------------------
    # Stage 4: Update w += alpha * (A * x)
    # for i in [0, n):
    #   s = sum_j A[i*n+j] * x[j]
    #   w[i] += alpha * s
    # ------------------------------------------------------------
    xor %r8, %r8            # i = 0
.L4_outer:
    cmp %rbx, %r8
    jge .L4_done

    # Row base
    mov %r8, %rax
    imul %rbx, %rax
    lea (%r12,%rax,8), %rax     # row_ptr

    # Accumulators
    xorpd %xmm4, %xmm4          # scalar accumulator
    vxorpd %ymm7, %ymm7, %ymm7  # vector accumulator
    
    # Inner loop - process 4 elements at a time if n >= 4
    xor %rcx, %rcx              # j = 0
    mov %rbx, %rdi
    sub $4, %rdi
    jl .L4_scalar

.L4_vec:
    cmp %rcx, %rbx
    jle .L4_rem_start
    
    mov %rbx, %rdi
    sub %rcx, %rdi
    cmp $4, %rdi
    jl .L4_scalar_loop
    
    vmovupd (%rax,%rcx,8), %ymm5   # A[i][j..j+3]
    vmovupd (%r11,%rcx,8), %ymm6   # x[j..j+3]
    vmulpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7
    add $4, %rcx
    jmp .L4_vec

.L4_scalar_loop:
    jmp .L4_scalar_entry

.L4_rem_start:
    mov %rbx, %rdi
    and $3, %rdi
    test %rdi, %rdi
    jz .L4_reduce
    jmp .L4_scalar_entry

.L4_scalar:
    xor %rcx, %rcx
.L4_scalar_entry:
    cmp %rbx, %rcx
    jge .L4_reduce
    movsd (%rax,%rcx,8), %xmm5
    mulsd (%r11,%rcx,8), %xmm5
    addsd %xmm5, %xmm4
    inc %rcx
    jmp .L4_scalar_entry

.L4_reduce:
    # Reduce vector accumulator
    vextractf128 $1, %ymm7, %xmm6
    vaddpd %xmm6, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovddup %xmm7, %xmm6
    vaddpd %xmm6, %xmm7, %xmm7
    
    # Combine scalar and vector accumulators
    vmovsd %xmm7, %xmm5, %xmm5  # xmm5 = vector sum (low 64 bits)
    addsd %xmm4, %xmm5           # total sum
    
    # w[i] += alpha * s
    mulsd %xmm0, %xmm5
    addsd (%r10,%r8,8), %xmm5    # r10 = w
    movsd %xmm5, (%r10,%r8,8)
    
    inc %r8
    jmp .L4_outer
.L4_done:

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
