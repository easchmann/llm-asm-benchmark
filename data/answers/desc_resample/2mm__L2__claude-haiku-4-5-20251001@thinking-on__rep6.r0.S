.globl mm2

mm2:
  # Arguments:
  # rdi: ni, rsi: nj, rdx: nk, rcx: nl
  # xmm0: alpha, xmm1: beta
  # r8: tmp, r9: A
  # [rsp+8]: B, [rsp+16]: C, [rsp+24]: D
  
  push %rbx
  push %r14
  push %r15
  
  # Read stack arguments (offsets adjusted for 3 pushes)
  mov 32(%rsp), %r10  # B
  mov 40(%rsp), %r11  # C
  mov 48(%rsp), %r12  # D
  
  # Step 1: Compute tmp = alpha * A * B
  # tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j] for k in 0..nk-1)
  
  xor %r14, %r14      # i = 0
  
.L_i1_loop:
  cmp %rdi, %r14
  jge .L_i1_end
  
  xor %r15, %r15      # j = 0
  
.L_j1_loop:
  cmp %rsi, %r15
  jge .L_j1_end
  
  xorpd %xmm2, %xmm2  # sum = 0
  xor %rax, %rax      # k = 0
  
.L_k1_loop:
  cmp %rdx, %rax
  jge .L_k1_end
  
  # Load A[i*nk + k]
  mov %r14, %rbx
  imul %rdx, %rbx
  add %rax, %rbx
  movsd (%r9, %rbx, 8), %xmm3
  
  # Load B[k*nj + j]
  mov %rax, %rbx
  imul %rsi, %rbx
  add %r15, %rbx
  movsd (%r10, %rbx, 8), %xmm4
  
  mulsd %xmm3, %xmm4
  addsd %xmm4, %xmm2
  
  inc %rax
  jmp .L_k1_loop
  
.L_k1_end:
  
  # Store tmp[i*nj + j] = alpha * sum
  mulsd %xmm0, %xmm2
  mov %r14, %rbx
  imul %rsi, %rbx
  add %r15, %rbx
  movsd %xmm2, (%r8, %rbx, 8)
  
  inc %r15
  jmp .L_j1_loop
  
.L_j1_end:
  
  inc %r14
  jmp .L_i1_loop
  
.L_i1_end:
  
  # Step 2: Compute D = tmp * C + beta * D
  # D[i*nl + l] = sum(tmp[i*nj + j] * C[j*nl + l] for j in 0..nj-1) + beta * D[i*nl + l]
  
  xor %r14, %r14      # i = 0
  
.L_i2_loop:
  cmp %rdi, %r14
  jge .L_i2_end
  
  xor %r15, %r15      # l = 0
  
.L_l2_loop:
  cmp %rcx, %r15
  jge .L_l2_end
  
  xorpd %xmm2, %xmm2  # sum = 0
  xor %rax, %rax      # j = 0
  
.L_j2_loop:
  cmp %rsi, %rax
  jge .L_j2_end
  
  # Load tmp[i*nj + j]
  mov %r14, %rbx
  imul %rsi, %rbx
  add %rax, %rbx
  movsd (%r8, %rbx, 8), %xmm3
  
  # Load C[j*nl + l]
  mov %rax, %rbx
  imul %rcx, %rbx
  add %r15, %rbx
  movsd (%r11, %rbx, 8), %xmm4
  
  mulsd %xmm3, %xmm4
  addsd %xmm4, %xmm2
  
  inc %rax
  jmp .L_j2_loop
  
.L_j2_end:
  
  # D[i*nl + l] = sum + beta * D[i*nl + l]
  mov %r14, %rbx
  imul %rcx, %rbx
  add %r15, %rbx
  
  movsd (%r12, %rbx, 8), %xmm3
  mulsd %xmm1, %xmm3
  addsd %xmm3, %xmm2
  movsd %xmm2, (%r12, %rbx, 8)
  
  inc %r15
  jmp .L_l2_loop
  
.L_l2_end:
  
  inc %r14
  jmp .L_i2_loop
  
.L_i2_end:
  
  pop %r15
  pop %r14
  pop %rbx
  ret
