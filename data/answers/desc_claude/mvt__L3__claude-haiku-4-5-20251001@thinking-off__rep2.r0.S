.text
.globl mvt

mvt:
  # Arguments (System V AMD64 ABI):
  # rdi = n
  # rsi = x1
  # rdx = x2
  # rcx = y_1
  # r8 = y_2
  # r9 = A
  
  # We'll compute:
  # x1 += A * y_1
  # x2 += A^T * y_2
  
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # r12 = n
  # r13 = x1
  # r14 = x2
  # r15 = y_1
  # rbx = y_2
  # r10 = A
  
  mov %rdi, %r12          # r12 = n
  mov %rsi, %r13          # r13 = x1
  mov %rdx, %r14          # r14 = x2
  mov %rcx, %r15          # r15 = y_1
  mov %r8, %rbx           # rbx = y_2
  mov %r9, %r10           # r10 = A
  
  # First: x1 += A * y_1
  # For each row i: x1[i] += sum_j(A[i*n+j] * y_1[j])
  
  xor %rax, %rax          # rax = i (row counter)
  
.loop_rows_1:
  cmp %rax, %r12
  jle .done_rows_1
  
  # Load x1[i]
  vmovsd (%r13, %rax, 8), %xmm0
  
  # Inner loop: sum A[i*n+j] * y_1[j] for j = 0..n-1
  xor %rcx, %rcx          # rcx = j (column counter)
  vxorpd %xmm1, %xmm1, %xmm1  # xmm1 = sum
  
.loop_cols_1:
  cmp %rcx, %r12
  jle .end_cols_1
  
  # Load A[i*n+j]
  mov %rax, %r11
  imul %r12, %r11         # r11 = i*n
  add %rcx, %r11          # r11 = i*n+j
  vmovsd (%r10, %r11, 8), %xmm2  # xmm2 = A[i*n+j]
  
  # Load y_1[j]
  vmovsd (%r15, %rcx, 8), %xmm3  # xmm3 = y_1[j]
  
  # Multiply and accumulate
  vmulsd %xmm2, %xmm3, %xmm2
  vaddsd %xmm1, %xmm2, %xmm1
  
  inc %rcx
  jmp .loop_cols_1
  
.end_cols_1:
  # Add sum to x1[i]
  vaddsd %xmm0, %xmm1, %xmm1
  vmovsd %xmm1, (%r13, %rax, 8)
  
  inc %rax
  jmp .loop_rows_1
  
.done_rows_1:
  
  # Second: x2 += A^T * y_2
  # For each column j: x2[j] += sum_i(A[i*n+j] * y_2[i])
  
  xor %rax, %rax          # rax = j (column counter)
  
.loop_cols_2:
  cmp %rax, %r12
  jle .done_cols_2
  
  # Load x2[j]
  vmovsd (%r14, %rax, 8), %xmm0
  
  # Inner loop: sum A[i*n+j] * y_2[i] for i = 0..n-1
  xor %rcx, %rcx          # rcx = i (row counter)
  vxorpd %xmm1, %xmm1, %xmm1  # xmm1 = sum
  
.loop_rows_2:
  cmp %rcx, %r12
  jle .end_rows_2
  
  # Load A[i*n+j]
  mov %rcx, %r11
  imul %r12, %r11         # r11 = i*n
  add %rax, %r11          # r11 = i*n+j
  vmovsd (%r10, %r11, 8), %xmm2  # xmm2 = A[i*n+j]
  
  # Load y_2[i]
  vmovsd (%rbx, %rcx, 8), %xmm3  # xmm3 = y_2[i]
  
  # Multiply and accumulate
  vmulsd %xmm2, %xmm3, %xmm2
  vaddsd %xmm1, %xmm2, %xmm1
  
  inc %rcx
  jmp .loop_rows_2
  
.end_rows_2:
  # Add sum to x2[j]
  vaddsd %xmm0, %xmm1, %xmm1
  vmovsd %xmm1, (%r14, %rax, 8)
  
  inc %rax
  jmp .loop_cols_2
  
.done_cols_2:
  
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
