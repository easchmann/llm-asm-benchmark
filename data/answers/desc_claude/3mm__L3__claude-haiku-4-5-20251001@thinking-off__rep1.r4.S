.globl mm3

mm3:
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  sub $8, %rsp          # Align stack
  
  mov %rdi, %r12        # r12 = ni
  mov %rsi, %r13        # r13 = nj
  mov %rdx, %r14        # r14 = nk
  mov %rcx, %r15        # r15 = nl
  mov %r8, %rbx         # rbx = nm
  mov %r9, %r10         # r10 = E
  mov 16(%rbp), %r11    # r11 = A
  mov 24(%rbp), %rdi    # rdi = B
  mov 32(%rbp), %rsi    # rsi = F
  mov 40(%rbp), %rdx    # rdx = C
  mov 48(%rbp), %rcx    # rcx = D
  mov 56(%rbp), %r8     # r8 = G
  
  # Compute E = A * B
  xor %r9, %r9          # r9 = i
.loop_ab_i:
  cmp %r12, %r9
  jge .end_ab_i
  xor %rax, %rax        # rax = j
.loop_ab_j:
  cmp %r13, %rax
  jge .end_ab_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx        # rbx = k
.loop_ab_k:
  cmp %r14, %rbx
  jge .end_ab_k
  mov %r9, %rcx
  imul %r14, %rcx
  add %rbx, %rcx
  movsd (%r11,%rcx,8), %xmm1
  mov %rbx, %rcx
  imul %r13, %rcx
  add %rax, %rcx
  movsd (%rdi,%rcx,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_ab_k
.end_ab_k:
  mov %r9, %rcx
  imul %r13, %rcx
  add %rax, %rcx
  movsd %xmm0, (%r10,%rcx,8)
  inc %rax
  jmp .loop_ab_j
.end_ab_j:
  inc %r9
  jmp .loop_ab_i
.end_ab_i:
  
  # Compute F = C * D
  xor %r9, %r9          # r9 = i
.loop_cd_i:
  cmp %r13, %r9
  jge .end_cd_i
  xor %rax, %rax        # rax = j
.loop_cd_j:
  cmp %r15, %rax
  jge .end_cd_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx        # rbx = k
.loop_cd_k:
  cmp %r8, %rbx
  jge .end_cd_k
  mov %r9, %rcx
  imul %r8, %rcx
  add %rbx, %rcx
  movsd (%rcx,%rdx), %xmm1
  mov %rbx, %rcx
  imul %r15, %rcx
  add %rax, %rcx
  movsd (%rcx,%rdx), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_cd_k
.end_cd_k:
  mov %r9, %rcx
  imul %r15, %rcx
  add %rax, %rcx
  movsd %xmm0, (%rsi,%rcx,8)
  inc %rax
  jmp .loop_cd_j
.end_cd_j:
  inc %r9
  jmp .loop_cd_i
.end_cd_i:
  
  # Compute G = E * F
  xor %r9, %r9          # r9 = i
.loop_ef_i:
  cmp %r12, %r9
  jge .end_ef_i
  xor %rax, %rax        # rax = j
.loop_ef_j:
  cmp %r15, %rax
  jge .end_ef_j
  xorpd %xmm0, %xmm0
  xor %rbx, %rbx        # rbx = k
.loop_ef_k:
  cmp %r13, %rbx
  jge .end_ef_k
  mov %r9, %rcx
  imul %r13, %rcx
  add %rbx, %rcx
  movsd (%r10,%rcx,8), %xmm1
  mov %rbx, %rcx
  imul %r15, %rcx
  add %rax, %rcx
  movsd (%rsi,%rcx,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %rbx
  jmp .loop_ef_k
.end_ef_k:
  mov %r9, %rcx
  imul %r15, %rcx
  add %rax, %rcx
  movsd %xmm0, (%r8,%rcx,8)
  inc %rax
  jmp .loop_ef_j
.end_ef_j:
  inc %r9
  jmp .loop_ef_i
.end_ef_i:
  
  add $8, %rsp
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
