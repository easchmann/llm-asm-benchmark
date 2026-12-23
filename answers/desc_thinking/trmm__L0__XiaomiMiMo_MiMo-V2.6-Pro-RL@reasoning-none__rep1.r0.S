.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments:
    # rdi: long m
    # rsi: long n
    # xmm0: double alpha
    # rdx: const double *A
    # rcx: double *B

    # Ensure register contents persist if we call helper functions
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    movsd %xmm0, %xmm1  # xmm1 = alpha

    # Outer loop: i from m-1 down to 0
    mov %r12, %r8       # i = m
    dec %r8             # i = m - 1

.outer_loop:
    cmp $0, %r8
    jl .done_outer

    # B_row_ptr = B + i * n * 8
    mov %r8, %rax       # i
    imul %r13, %rax     # i * n
    shl $3, %rax        # i * n * 8
    add %r15, %rax      # rax = &B[i][0]
    mov %rax, %r9       # r9 = &B[i][0] (Target row)

    # A_col_ptr = A + i * 8
    mov %r8, %rax       # i
    shl $3, %rax        # i * 8
    add %r14, %rax      # rax = &A[0][i]
    mov %rax, %r10      # r10 = &A[0][i]

    # Inner loop: k from i + 1 to m-1
    mov %r8, %rbx       # k = i
    inc %rbx            # k = i + 1

.inner_loop:
    cmp %r12, %rbx
    jge .done_inner

    # Check if this iteration has work to do
    # We need B_row_ptr (r9), ColumnBase (r10), A_val, B_row_k_ptr
    mov %rbx, %rax
    shl $3, %rax
    imul %r13, %rax     # k * n * 8
    add %r15, %rax      # rax = &B[k][0]
    
    # Load alpha coefficient
    movq (%r10), %xmm2  # xmm2 = A[k][i] (heap)

    # Innermost loop over n
    vzeroupper
    vmovsd %xmm1, %xmm1 # No-op touch or keep xmm1

    # Loop setup: rcx = j, rdx = limit
    xor %ecx, %ecx      # j = 0

.column_loop_v:
    # Check if we can vectorize 4 doubles
    mov %r13, %rdx
    sub %rcx, %rdx      # remaining = n - j
    cmp $4, %rdx
    jl .column_loop_s

    # Load B[k][j...j+3]
    vmovupd (%rax, %rcx, 8), %ymm5
    
    # Broadcast A[k][i]
    vbroadcastsd %xmm2, %ymm4

    # Load B[i][j...j+3]
    vmovupd (%r9, %rcx, 8), %ymm3

    # Multiply and add
    vfmadd231pd %ymm4, %ymm5, %ymm3

    # Store
    vmovupd %ymm3, (%r9, %rcx, 8)

    add $4, %rcx
    jmp .column_loop_v

.column_loop_s:
    cmp %rcx, %r13
    je .next_k

    vmovsd (%rax, %rcx, 8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd (%r9, %rcx, 8), %xmm5, %xmm5
    vmovsd %xmm5, (%r9, %rcx, 8)

    inc %rcx
    jmp .column_loop_s

.next_k:
    add %r13, %r10      # Update A pointer for next k (A + i*8 + k*m*8 -> subtle logic)
    # Wait, A pointer logic:
    # A_ptr for k=0 is &A[0][i] = A + i*8
    # A_ptr for k=1 is &A[1][i] = A + m*8 + i*8
    # Difference is m*8.
    
    inc %rbx
    jmp .inner_loop

.done_inner:
    # Multiply row i by alpha
    vzeroupper
    vmovsd %xmm1, %xmm1 # alpha is in xmm1

    xor %ecx, %ecx

.scale_loop_v:
    mov %r13, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .scale_loop_s

    vmovupd (%r9, %rcx, 8), %ymm3
    vbroadcastsd %xmm1, %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r9, %rcx, 8)
    
    add $4, %rcx
    jmp .scale_loop_v

.scale_loop_s:
    cmp %rcx, %r13
    je .next_i

    vmovsd (%r9, %rcx, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r9, %rcx, 8)

    inc %rcx
    jmp .scale_loop_s

.next_i:
    dec %r8
    jmp .outer_loop

.done_outer:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
