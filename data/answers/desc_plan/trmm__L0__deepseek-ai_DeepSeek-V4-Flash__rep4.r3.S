.globl trmm
.text

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n

    # Broadcast alpha to ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute n_vec and n_tail
    movq %r13, %r10
    andq $-4, %r10           # r10 = n_vec
    movq %r13, %r11
    andq $3, %r11            # r11 = n_tail

    # Outer loop over i = 0 .. m-1
    xorq %r8, %r8            # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    # Compute B_row_i = B + i*n*8
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # i*n*8
    addq %rcx, %rax          # B + i*n*8
    movq %rax, %r14          # r14 = pointer to row i of B

    # Compute A_col = A + i*8
    movq %r8, %rax
    shlq $3, %rax            # i*8
    addq %rdx, %rax          # A + i*8
    movq %rax, %r15          # r15 = pointer to column i of A

    # Vector part: process j in blocks of 4
    xorq %r9, %r9            # j = 0
    cmpq %r10, %r9
    jge .Ltail

.Ljblock:
    # pB_out = B_row_i + j*8
    movq %r9, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %rbx   # rbx = &B[i*n + j]

    # pB_k = B + (i+1)*n*8 + j*8
    movq %r13, %rax
    shlq $3, %rax            # n*8
    addq %rax, %r14          # r14 = B + (i+1)*n*8 (base for k loop)
    movq %r9, %rax
    shlq $3, %rax
    addq %rax, %r14          # r14 = B + (i+1)*n*8 + j*8
    
    # Save the original j offset for later
    movq %r9, %rsi

    # Accumulator ymm4 = 0
    vxorps %ymm4, %ymm4, %ymm4

    # k = i+1
    movq %r8, %rbx           # k counter
    incq %rbx

    # A_ptr starts at A + i*8 (column i, row 0)
    movq %r15, %rax

.Lk_loop:
    cmpq %r12, %rbx
    jge .Lk_done

    # Load scalar a = A[k*m + i]
    # Since rax points to A + i*8 + (k-used)*m*8
    # We need: A[k*m + i] = A + (k*m + i)*8
    # Our rax currently = A + i*8 + (k-1)*m*8 for each step
    # So load from rax
    vmovsd (%rax), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load 4 doubles from pB_k (r14)
    vmovupd (%r14), %ymm2

    # FMA: ymm4 += a * b
    vfmadd231pd %ymm2, %ymm3, %ymm4

    # Increment pB_k by n*8
    movq %r13, %rdi
    shlq $3, %rdi
    addq %rdi, %r14

    # Move A pointer to next row: add m*8
    movq %r12, %rdi
    shlq $3, %rdi
    addq %rdi, %rax

    # Increment k
    incq %rbx
    jmp .Lk_loop

.Lk_done:
    # Multiply accumulator by alpha
    vmulpd %ymm1, %ymm4, %ymm4

    # Restore pointer to B_row_i
    movq %r13, %rax
    shlq $3, %rax            # n*8
    subq %rax, %r14          # r14 = B_row_i + j*8 (approximately)
    # Actually we need to recompute B_row_i + j*8
    # B_row_i = B + i*n*8, we saved it earlier - let's recompute
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # i*n*8
    movq %rcx, %rdi
    addq %rax, %rdi          # rdi = B_row_i
    movq %rsi, %rax
    shlq $3, %rax            # j*8
    addq %rax, %rdi          # rdi = &B[i*n + j]

    # Store result
    vmovupd %ymm4, (%rdi)

    # Next j block
    addq $4, %r9
    cmpq %r10, %r9
    jl .Ljblock

.Ltail:
    # Handle tail (1-3 columns) scalar
    cmpq $0, %r11
    je .Lnext_i

    # For t = 0; t < n_tail; t++
    xorq %r9, %r9           # t = 0
.Ltail_loop:
    cmpq %r11, %r9
    jge .Lnext_i

    # j = n_vec + t
    movq %r10, %rax
    addq %r9, %rax           # j = n_vec + t

    # Compute &B[i*n + j]
    movq %r8, %rdi
    imulq %r13, %rdi         # i*n
    addq %rax, %rdi          # i*n + j
    shlq $3, %rdi
    addq %rcx, %rdi          # &B[i*n + j]
    movq %rdi, %rbx          # save pointer to original B value

    # Load original B[i*n+j]
    vmovsd (%rbx), %xmm2

    # sum = 0.0
    vxorps %xmm5, %xmm5, %xmm5

    # k = i+1
    movq %r8, %rsi
    incq %rsi

.Ltail_k_loop:
    cmpq %r12, %rsi
    jge .Ltail_k_done

    # Compute A[k*m + i]
    movq %rsi, %rax
    imulq %r12, %rax        # k*m
    addq %r8, %rax          # k*m + i
    shlq $3, %rax
    addq %rdx, %rax          # &A[k*m + i]
    vmovsd (%rax), %xmm3    # a

    # Compute B[k*n + j]
    movq %rsi, %rax
    imulq %r13, %rax        # k*n
    movq %r10, %rdi
    addq %r9, %rdi          # j = n_vec + t
    addq %rdi, %rax         # k*n + j
    shlq $3, %rax
    addq %rcx, %rax          # &B[k*n + j]
    vmovsd (%rax), %xmm4    # b

    # sum += a * b
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5

    incq %rsi
    jmp .Ltail_k_loop

.Ltail_k_done:
    # B[i*n+j] = alpha * (original + sum)
    vaddsd %xmm2, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%rbx)

    incq %r9
    jmp .Ltail_loop

.Lnext_i:
    # Next i
    incq %r8
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
