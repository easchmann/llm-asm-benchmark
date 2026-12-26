.globl syrk

syrk:
  # Arguments (System V AMD64 ABI):
  # rdi = n (long)
  # rsi = m (long)
  # xmm0 = alpha (double)
  # xmm1 = beta (double)
  # r8 = C (double *)
  # r9 = A (const double *)
  #
  # Computes: C = beta*C + alpha*A*A^T (lower triangle only)
  
  pushq %rbx
  pushq %r12
  pushq %r13
  pushq %r14
  
  movq %rdi, %r12      # r12 = n
  movq %rsi, %r13      # r13 = m
  movq %r8, %r14       # r14 = C pointer
  
  xorq %r10, %r10      # i = 0
  
loop_i:
  cmpq %r12, %r10
  jge end_i
  
  xorq %r11, %r11      # j = 0
  
loop_j:
  cmpq %r10, %r11
  jg end_j
  
  # Compute C[i,j] = beta*C[i,j] + alpha * sum_k(A[i,k] * A[j,k])
  
  # Calculate address of C[i,j]: i*n + j
  movq %r10, %rax
  imulq %r12, %rax
  addq %r11, %rax
  
  # Load C[i,j]
  movsd (%r14,%rax,8), %xmm2
  
  # Multiply by beta
  mulsd %xmm1, %xmm2
  
  # Initialize accumulator for dot product
  pxor %xmm3, %xmm3
  xorq %rbx, %rbx      # k = 0
  
loop_k:
  cmpq %r13, %rbx
  jge end_k
  
  # Load A[i,k] at address i*m + k
  movq %r10, %rax
  imulq %r13, %rax
  addq %rbx, %rax
  movsd (%r9,%rax,8), %xmm4
  
  # Load A[j,k] at address j*m + k
  movq %r11, %rax
  imulq %r13, %rax
  addq %rbx, %rax
  movsd (%r9,%rax,8), %xmm5
  
  # Multiply A[i,k] * A[j,k]
  mulsd %xmm5, %xmm4
  
  # Add to accumulator
  addsd %xmm4, %xmm3
  
  incq %rbx
  jmp loop_k
  
end_k:
  # Multiply dot product by alpha
  mulsd %xmm0, %xmm3
  
  # Add to beta*C[i,j]
  addsd %xmm3, %xmm2
  
  # Store result back to C[i,j]
  movq %r10, %rax
  imulq %r12, %rax
  addq %r11, %rax
  movsd %xmm2, (%r14,%rax,8)
  
  incq %r11
  jmp loop_j
  
end_j:
  incq %r10
  jmp loop_i
  
end_i:
  popq %r14
  popq %r13
  popq %r12
  popq %rbx
  ret
