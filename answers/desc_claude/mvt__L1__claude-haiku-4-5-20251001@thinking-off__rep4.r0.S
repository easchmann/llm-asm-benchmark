.globl mvt
.text
.align 16
mvt:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    # We need to compute:
    # x1[i] += sum_j(A[i*n + j] * y_1[j])  for each row i
    # x2[i] += sum_j(A[j*n + i] * y_2[j])  for each column i
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = x1
    mov %rdx, %r14          # r14 = x2
    mov %rcx, %r15          # r15 = y_1
    # r8 already has y_2
    # r9 already has A
    
    test %r12, %r12
    jle .Ldone
    
    # Process rows for x1
    xor %rbx, %rbx          # rbx = row counter i
    
.Lrow_loop:
    cmp %rbx, %r12
    jle .Lrows_done
    
    # Load current x1[i]
    movsd (%r13, %rbx, 8), %xmm0
    
    # Compute A[i*n + j] * y_1[j] sum
    xor %rax, %rax          # rax = column counter j
    
.Lrow_inner:
    cmp %rax, %r12
    jle .Lrow_inner_done
    
    # Compute index: i*n + j
    mov %rbx, %r10
    imul %r12, %r10
    add %rax, %r10
    
    # Load A[i*n + j] and y_1[j]
    movsd (%r9, %r10, 8), %xmm1
    movsd (%r15, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .Lrow_inner
    
.Lrow_inner_done:
    # Store result in x1[i]
    movsd %xmm0, (%r13, %rbx, 8)
    
    inc %rbx
    jmp .Lrow_loop
    
.Lrows_done:
    # Process columns for x2
    xor %rbx, %rbx          # rbx = column counter i
    
.Lcol_loop:
    cmp %rbx, %r12
    jle .Lcols_done
    
    # Load current x2[i]
    movsd (%r14, %rbx, 8), %xmm0
    
    # Compute A[j*n + i] * y_2[j] sum
    xor %rax, %rax          # rax = row counter j
    
.Lcol_inner:
    cmp %rax, %r12
    jle .Lcol_inner_done
    
    # Compute index: j*n + i
    mov %rax, %r10
    imul %r12, %r10
    add %rbx, %r10
    
    # Load A[j*n + i] and y_2[j]
    movsd (%r9, %r10, 8), %xmm1
    movsd (%r8, %rax, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .Lcol_inner
    
.Lcol_inner_done:
    # Store result in x2[i]
    movsd %xmm0, (%r14, %rbx, 8)
    
    inc %rbx
    jmp .Lcol_loop
    
.Lcols_done:
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
