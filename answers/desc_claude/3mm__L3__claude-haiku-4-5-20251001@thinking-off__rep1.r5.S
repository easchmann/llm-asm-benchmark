.globl mm3

mm3:
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  sub $8, %rsp
  
  mov %rdi, %r12        # r12 = ni
  mov %rsi, %r13        # r13 = nj
  mov %rdx, %r14        # r14 = nk
  mov %rcx, %r15        # r15 = nl
  mov %r8, %rbx         # rbx = nm
  mov %r9, %r10         # r10 = E
  mov 16(%rbp), %r11    # r11 = A
  mov 24(%rbp), %rax    # rax = B
  mov 32(%rbp), %rdi    # rdi = F
  mov 40(%rbp), %rdx    # rdx = C
  mov 48(%rbp), %rsi    # rsi = D
  mov 56(%rbp), %r8     # r8 = G
  
  # Compute E = A * B
  xor %r9, %r9
.ab_i:
  cmp %r12, %r9
  jge .ab_done
  xor %rcx, %rcx
.ab_j:
  cmp %r13, %rcx
  jge .ab_j_done
  xorpd %xmm0, %xmm0
  xor %r7, %r7
.ab_k:
  cmp %r14, %r7
  jge .ab_k_done
  mov %r9, %r6
  imul %r14, %r6
  add %r7, %r6
  movsd (%r11,%r6,8), %xmm1
  mov %r7, %r6
  imul %r13, %r6
  add %rcx, %r6
  movsd (%rax,%r6,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %r7
  jmp .ab_k
.ab_k_done:
  mov %r9, %r6
  imul %r13, %r6
  add %rcx, %r6
  movsd %xmm0, (%r10,%r6,8)
  inc %rcx
  jmp .ab_j
.ab_j_done:
  inc %r9
  jmp .ab_i
.ab_done:
  
  # Compute F = C * D
  xor %r9, %r9
.cd_i:
  cmp %r13, %r9
  jge .cd_done
  xor %rcx, %rcx
.cd_j:
  cmp %r15, %rcx
  jge .cd_j_done
  xorpd %xmm0, %xmm0
  xor %r7, %r7
.cd_k:
  cmp %rbx, %r7
  jge .cd_k_done
  mov %r9, %r6
  imul %rbx, %r6
  add %r7, %r6
  movsd (%rdx,%r6,8), %xmm1
  mov %r7, %r6
  imul %r15, %r6
  add %rcx, %r6
  movsd (%rsi,%r6,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %r7
  jmp .cd_k
.cd_k_done:
  mov %r9, %r6
  imul %r15, %r6
  add %rcx, %r6
  movsd %xmm0, (%rdi,%r6,8)
  inc %rcx
  jmp .cd_j
.cd_j_done:
  inc %r9
  jmp .cd_i
.cd_done:
  
  # Compute G = E * F
  xor %r9, %r9
.ef_i:
  cmp %r12, %r9
  jge .ef_done
  xor %rcx, %rcx
.ef_j:
  cmp %r15, %rcx
  jge .ef_j_done
  xorpd %xmm0, %xmm0
  xor %r7, %r7
.ef_k:
  cmp %r13, %r7
  jge .ef_k_done
  mov %r9, %r6
  imul %r13, %r6
  add %r7, %r6
  movsd (%r10,%r6,8), %xmm1
  mov %r7, %r6
  imul %r15, %r6
  add %rcx, %r6
  movsd (%rdi,%r6,8), %xmm2
  mulsd %xmm2, %xmm1
  addsd %xmm1, %xmm0
  inc %r7
  jmp .ef_k
.ef_k_done:
  mov %r9, %r6
  imul %r15, %r6
  add %rcx, %r6
  movsd %xmm0, (%r8,%r6,8)
  inc %rcx
  jmp .ef_j
.ef_j_done:
  inc %r9
  jmp .ef_i
.ef_done:
  
  add $8, %rsp
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
