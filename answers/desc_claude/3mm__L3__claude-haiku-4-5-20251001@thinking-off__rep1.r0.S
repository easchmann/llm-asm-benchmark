.globl mm3

mm3:
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  mov %rdi, %r12          # r12 = ni
  mov %rsi, %r13          # r13 = nj
  mov %rdx, %r14          # r14 = nk
  mov %rcx, %r15          # r15 = nl
  mov %r8, %rbx           # rbx = nm
  mov %r9, %rdi           # rdi = E
  mov 16(%rbp), %rsi      # rsi = A
  mov 24(%rbp), %rdx      # rdx = B
  mov 32(%rbp), %rcx      # rcx = F
  mov 40(%rbp), %r8       # r8 = C
  mov 48(%rbp), %r9       # r9 = D
  mov 56(%rbp), %r10      # r10 = G
  
  # Compute E = A * B
  xor %r11, %r11
.loop_ab_i:
  cmp %r12, %r11
  jge .end_ab_i
  xor %r8d, %r8d
.loop_ab_j:
  cmp %r13, %r8d
  jge .end_ab_j
  movsd $0, %xmm0
  xor %rcx, %rcx
.loop_ab_k:
  cmp %r14, %rcx
  jge .end_ab_k
  mov %r11, %rax
  imul %r14, %rax
  add %rcx, %rax
  movsd (%rsi,%rax,8), %xmm1
  mov %rcx, %rax
  imul %r13, %rax
  add %r8, %rax
  movsd (%rdx,%rax,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rcx
  jmp .loop_ab_k
.end_ab_k:
  mov %r11, %rax
  imul %r13, %rax
  add %r8, %rax
  movsd %xmm0, (%rdi,%rax,8)
  inc %r8d
  jmp .loop_ab_j
.end_ab_j:
  inc %r11
  jmp .loop_ab_i
.end_ab_i:
  
  # Compute F = C * D
  xor %r11, %r11
.loop_cd_i:
  cmp %r13, %r11
  jge .end_cd_i
  xor %r8d, %r8d
.loop_cd_j:
  cmp %r15, %r8d
  jge .end_cd_j
  movsd $0, %xmm0
  xor %r2, %r2
.loop_cd_k:
  cmp %rbx, %r2
  jge .end_cd_k
  mov %r11, %rax
  imul %rbx, %rax
  add %r2, %rax
  mov 40(%rbp), %r6
  movsd (%r6,%rax,8), %xmm1
  mov %r2, %rax
  imul %r15, %rax
  add %r8, %rax
  mov 48(%rbp), %r6
  movsd (%r6,%rax,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %r2
  jmp .loop_cd_k
.end_cd_k:
  mov %r11, %rax
  imul %r15, %rax
  add %r8, %rax
  mov 32(%rbp), %r6
  movsd %xmm0, (%r6,%rax,8)
  inc %r8d
  jmp .loop_cd_j
.end_cd_j:
  inc %r11
  jmp .loop_cd_i
.end_cd_i:
  
  # Compute G = E * F
  xor %r11, %r11
.loop_ef_i:
  cmp %r12, %r11
  jge .end_ef_i
  xor %r8d, %r8d
.loop_ef_j:
  cmp %r15, %r8d
  jge .end_ef_j
  movsd $0, %xmm0
  xor %r2, %r2
.loop_ef_k:
  cmp %r13, %r2
  jge .end_ef_k
  mov %r11, %rax
  imul %r13, %rax
  add %r2, %rax
  movsd (%rdi,%rax,8), %xmm1
  mov %r2, %rax
  imul %r15, %rax
  add %r8, %rax
  mov 32(%rbp), %r6
  movsd (%r6,%rax,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %r2
  jmp .loop_ef_k
.end_ef_k:
  mov %r11, %rax
  imul %r15, %rax
  add %r8, %rax
  mov 56(%rbp), %r6
  movsd %xmm0, (%r6,%rax,8)
  inc %r8d
  jmp .loop_ef_j
.end_ef_j:
  inc %r11
  jmp .loop_ef_i
.end_ef_i:
  
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
