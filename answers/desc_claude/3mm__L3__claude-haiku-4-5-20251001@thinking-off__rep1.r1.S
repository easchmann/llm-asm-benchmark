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
  xor %rax, %rax
.loop_ab_j:
  cmp %r13, %rax
  jge .end_ab_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx
.loop_ab_k:
  cmp %r14, %rbx
  jge .end_ab_k
  mov %r11, %r5
  imul %r14, %r5
  add %rbx, %r5
  movsd (%rsi,%r5,8), %xmm1
  mov %rbx, %r5
  imul %r13, %r5
  add %rax, %r5
  movsd (%rdx,%r5,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_ab_k
.end_ab_k:
  mov %r11, %r5
  imul %r13, %r5
  add %rax, %r5
  movsd %xmm0, (%rdi,%r5,8)
  inc %rax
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
  xor %rax, %rax
.loop_cd_j:
  cmp %r15, %rax
  jge .end_cd_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx
.loop_cd_k:
  cmp %r8, %rbx
  jge .end_cd_k
  mov %r11, %r5
  imul %r8, %r5
  add %rbx, %r5
  movsd (%r9,%r5,8), %xmm1
  mov %rbx, %r5
  imul %r15, %r5
  add %rax, %r5
  mov 48(%rbp), %r6
  movsd (%r6,%r5,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_cd_k
.end_cd_k:
  mov %r11, %r5
  imul %r15, %r5
  add %rax, %r5
  movsd %xmm0, (%rcx,%r5,8)
  inc %rax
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
  xor %rax, %rax
.loop_ef_j:
  cmp %r15, %rax
  jge .end_ef_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx
.loop_ef_k:
  cmp %r13, %rbx
  jge .end_ef_k
  mov %r11, %r5
  imul %r13, %r5
  add %rbx, %r5
  movsd (%rdi,%r5,8), %xmm1
  mov %rbx, %r5
  imul %r15, %r5
  add %rax, %r5
  movsd (%rcx,%r5,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_ef_k
.end_ef_k:
  mov %r11, %r5
  imul %r15, %r5
  add %rax, %r5
  movsd %xmm0, (%r10,%r5,8)
  inc %rax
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
