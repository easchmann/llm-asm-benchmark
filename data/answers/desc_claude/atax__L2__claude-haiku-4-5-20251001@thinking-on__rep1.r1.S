.globl atax

atax:
  push %r12
  push %r13
  
  # Step 1: Compute tmp = A x
  # For each row i: tmp[i] = sum_j A[i*n + j] * x[j]
  xor %r10d, %r10d  # i = 0
.L1_row_loop:
  cmp %r10, %rdi
  jge .L1_done
  
  xorpd %xmm0, %xmm0  # accumulator for tmp[i]
  
  # Pre-compute i*n
  mov %r10, %r12
  imul %rsi, %r12  # r12 = i*n
  
  xor %r11d, %r11d  # j = 0
  
  # Process 2 elements at a time using SSE2
.L1_pair_loop:
  mov %rsi, %r13
  sub %r11, %r13   # r13 = n - j
  cmp $2, %r13
  jl .L1_scalar_loop
  
  # Load 2 consecutive elements from A and x
  mov %r12, %rax
  add %r11, %rax   # rax = i*n + j
  
  movupd (%rdx, %rax, 8), %xmm1  # A[i*n+j], A[i*n+j+1]
  movupd (%rcx, %r11, 8), %xmm2  # x[j], x[j+1]
  
  mulpd %xmm2, %xmm1  # element-wise multiply
  
  # Horizontal sum: extract upper and add lower
  movapd %xmm1, %xmm2
  unpckhpd %xmm2, %xmm2  # duplicate upper element
  addpd %xmm2, %xmm1    # xmm1[0] now contains both products summed
  
  addsd %xmm1, %xmm0  # accumulate
  
  add $2, %r11
  jmp .L1_pair_loop
  
  # Handle remaining elements (0-1)
.L1_scalar_loop:
  cmp %r11, %rsi
  jge .L1_col_done
  
  mov %r12, %rax
  add %r11, %rax   # rax = i*n + j
  
  movsd (%rdx, %rax, 8), %xmm1
  movsd (%rcx, %r11, 8), %xmm2
  
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  
  inc %r11
  jmp .L1_scalar_loop
  
.L1_col_done:
  movsd %xmm0, (%r9, %r10, 8)  # store tmp[i]
  inc %r10
  jmp .L1_row_loop
  
.L1_done:
  # Step 2: Compute y = A^T tmp
  # For each column j: y[j] = sum_i A[i*n + j] * tmp[i]
  xor %r11d, %r11d  # j = 0
.L2_col_loop:
  cmp %r11, %rsi
  jge .L2_done
  
  xorpd %xmm0, %xmm0  # accumulator for y[j]
  xor %r10d, %r10d      # i = 0
  
.L2_row_loop:
  cmp %r10, %rdi
  jge .L2_row_done
  
  # Compute A[i*n + j]
  mov %r10, %rax
  imul %rsi, %rax   # rax = i*n
  add %r11, %rax    # rax = i*n + j
  
  movsd (%rdx, %rax, 8), %xmm1  # A[i*n + j]
  movsd (%r9, %r10, 8), %xmm2   # tmp[i]
  
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0  # accumulate
  
  inc %r10
  jmp .L2_row_loop
  
.L2_row_done:
  movsd %xmm0, (%r8, %r11, 8)  # store y[j]
  inc %r11
  jmp .L2_col_loop
  
.L2_done:
  pop %r13
  pop %r12
  ret
