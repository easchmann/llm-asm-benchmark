.globl mm2
mm2:
  push %rbp
  mov %rsp, %rbp
  
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # Load stack arguments
  mov 16(%rbp), %r10  # B
  mov 24(%rbp), %r11  # C
  mov 32(%rbp), %r12  # D
  
  # First pass: tmp = alpha * A * B
  xor %r13, %r13      # i = 0
.L_loop_i_1:
  cmp %rdi, %r13
  jge .L_end_i_1
  
  xor %r14, %r14      # j = 0
  
.L_loop_j_1_vec:
  mov %rsi, %rax
  sub $3, %rax
  cmp %rax, %r14
  jg .L_loop_j_1_scalar
  
  # Vectorized: process 4 j values at once
  vpxor %ymm2, %ymm2, %ymm2
  xor %r15, %r15      # k = 0
  
.L_loop_k_1_vec:
  cmp %rdx, %r15
  jge .L_end_k_1_vec
  
  # Load A[i*nk + k]
  mov %r13, %rax
  imul %rdx, %rax
  add %r15, %rax
  movsd (%r9, %rax, 8), %xmm3
  vpbroadcastsd %xmm3, %ymm3
  
  # Load B[k*nj + j:j+3]
  mov %r15, %rax
  imul %rsi, %rax
  add %r14, %rax
  vmovupd (%r10, %rax, 8), %ymm4
  
  vfmadd231pd %ymm4, %ymm3, %ymm2
  
  inc %r15
  jmp .L_loop_k_1_vec
  
.L_end_k_1_vec:
  # Multiply by alpha
  vpbroadcastsd %xmm0, %ymm5
  vmulpd %ymm5, %ymm2, %ymm2
  
  # Store to tmp[i*nj + j:j+3]
  mov %r13, %rax
  imul %rsi, %rax
  add %r14, %rax
  vmovupd %ymm2, (%r8, %rax, 8)
  
  add $4, %r14
  jmp .L_loop_j_1_vec
  
.L_loop_j_1_scalar:
  cmp %rsi, %r14
  jge .L_end_j_1
  
  pxor %xmm2, %xmm2
  xor %r15, %r15
  
.L_loop_k_1_scalar:
  cmp %rdx, %r15
  jge .L_end_k_1_scalar
  
  mov %r13, %rax
  imul %rdx, %rax
  add %r15, %rax
  movsd (%r9, %rax, 8), %xmm3
  
  mov %r15, %rax
  imul %rsi, %rax
  add %r14, %rax
  movsd (%r10, %rax, 8), %xmm4
  
  mulsd %xmm4, %xmm3
  addsd %xmm3, %xmm2
  
  inc %r15
  jmp .L_loop_k_1_scalar
  
.L_end_k_1_scalar:
  mulsd %xmm0, %xmm2
  mov %r13, %rax
  imul %rsi, %rax
  add %r14, %rax
  movsd %xmm2, (%r8, %rax, 8)
  
  inc %r14
  jmp .L_loop_j_1_scalar
  
.L_end_j_1:
  inc %r13
  jmp .L_loop_i_1
  
.L_end_i_1:
  
  # Second pass: D = tmp * C + beta * D
  xor %r13, %r13      # i = 0
  
.L_loop_i_2:
  cmp %rdi, %r13
  jge .L_end_i_2
  
  xor %r14, %r14      # l = 0
  
.L_loop_l_vec:
  mov %rcx, %rax
  sub $3, %rax
  cmp %rax, %r14
  jg .L_loop_l_scalar
  
  # Vectorized: process 4 l values at once
  vpxor %ymm2, %ymm2, %ymm2
  xor %r15, %r15      # j = 0
  
.L_loop_j_2_vec:
  cmp %rsi, %r15
  jge .L_end_j_2_vec
  
  # Load tmp[i*nj + j]
  mov %r13, %rax
  imul %rsi, %rax
  add %r15, %rax
  movsd (%r8, %rax, 8), %xmm3
  vpbroadcastsd %xmm3, %ymm3
  
  # Load C[j*nl + l:l+3]
  mov %r15, %rax
  imul %rcx, %rax
  add %r14, %rax
  vmovupd (%r11, %rax, 8), %ymm4
  
  vfmadd231pd %ymm4, %ymm3, %ymm2
  
  inc %r15
  jmp .L_loop_j_2_vec
  
.L_end_j_2_vec:
  # Load D[i*nl + l:l+3] and add beta * D
  mov %r13, %rax
  imul %rcx, %rax
  add %r14, %rax
  vmovupd (%r12, %rax, 8), %ymm3
  
  vpbroadcastsd %xmm1, %ymm5
  vmulpd %ymm5, %ymm3, %ymm3
  
  vaddpd %ymm3, %ymm2, %ymm2
  
  # Store to D[i*nl + l:l+3]
  mov %r13, %rax
  imul %rcx, %rax
  add %r14, %rax
  vmovupd %ymm2, (%r12, %rax, 8)
  
  add $4, %r14
  jmp .L_loop_l_vec
  
.L_loop_l_scalar:
  cmp %rcx, %r14
  jge .L_end_l
  
  pxor %xmm2, %xmm2
  xor %r15, %r15
  
.L_loop_j_2_scalar:
  cmp %rsi, %r15
  jge .L_end_j_2_scalar
  
  mov %r13, %rax
  imul %rsi, %rax
  add %r15, %rax
  movsd (%r8, %rax, 8), %xmm3
  
  mov %r15, %rax
  imul %rcx, %rax
  add %r14, %rax
  movsd (%r11, %rax, 8), %xmm4
  
  mulsd %xmm4, %xmm3
  addsd %xmm3, %xmm2
  
  inc %r15
  jmp .L_loop_j_2_scalar
  
.L_end_j_2_scalar:
  mov %r13, %rax
  imul %rcx, %rax
  add %r14, %rax
  movsd (%r12, %rax, 8), %xmm3
  mulsd %xmm1, %xmm3
  addsd %xmm3, %xmm2
  movsd %xmm2, (%r12, %rax, 8)
  
  inc %r14
  jmp .L_loop_l_scalar
  
.L_end_l:
  inc %r13
  jmp .L_loop_i_2
  
.L_end_i_2:
  
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
