.section .rodata
.align 8
const_0p125:
  .double 0.125

.section .text
.globl heat3d

heat3d:
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # rdi = tsteps
  # rsi = n
  # rdx = A
  # rcx = B
  
  # Calculate n*n (offset between i)
  mov %rsi, %r8
  imul %rsi, %r8  # r8 = n*n
  
  # n_max = n - 2
  mov %rsi, %r9
  sub $2, %r9
  
  # tsteps counter
  mov %rdi, %r15
  
  # Load 0.125 constant
  lea const_0p125(%rip), %r14
  movsd (%r14), %xmm7  # xmm7 = 0.125
  
.tstep_loop:
  test %r15, %r15
  jz .done
  
  # Update B from A
  mov $1, %r11  # i = 1
  
.loop_i_B:
  cmp %r9, %r11
  jg .update_A
  
  mov $1, %r12  # j = 1
  
.loop_j_B:
  cmp %r9, %r12
  jg .next_i_B
  
  mov $1, %r13  # k = 1
  
.loop_k_B:
  cmp %r9, %r13
  jg .next_j_B
  
  # Calculate index idx = (i*n + j)*n + k
  mov %r11, %rax
  imul %rsi, %rax     # rax = i*n
  add %r12, %rax      # rax += j
  imul %rsi, %rax     # rax = (i*n+j)*n
  add %r13, %rax      # rax += k
  
  # Load A[idx]
  movsd (%rdx, %rax, 8), %xmm0
  
  # D_i = A[idx+n*n] - 2*A[idx] + A[idx-n*n]
  lea 0(%rax, %r8), %r10
  movsd (%rdx, %r10, 8), %xmm1  # A[idx+n*n]
  mov %rax, %r10
  sub %r8, %r10
  movsd (%rdx, %r10, 8), %xmm2  # A[idx-n*n]
  
  movsd %xmm1, %xmm3
  subsd %xmm0, %xmm3
  subsd %xmm0, %xmm3
  addsd %xmm2, %xmm3
  
  # D_j = A[idx+n] - 2*A[idx] + A[idx-n]
  lea 0(%rax, %rsi), %r10
  movsd (%rdx, %r10, 8), %xmm1  # A[idx+n]
  mov %rax, %r10
  sub %rsi, %r10
  movsd (%rdx, %r10, 8), %xmm2  # A[idx-n]
  
  movsd %xmm1, %xmm4
  subsd %xmm0, %xmm4
  subsd %xmm0, %xmm4
  addsd %xmm2, %xmm4
  
  # D_k = A[idx+1] - 2*A[idx] + A[idx-1]
  movsd 8(%rdx, %rax, 8), %xmm1  # A[idx+1]
  movsd -8(%rdx, %rax, 8), %xmm2  # A[idx-1]
  
  movsd %xmm1, %xmm5
  subsd %xmm0, %xmm5
  subsd %xmm0, %xmm5
  addsd %xmm2, %xmm5
  
  # Sum stencils and apply
  addsd %xmm4, %xmm3
  addsd %xmm5, %xmm3
  mulsd %xmm7, %xmm3
  addsd %xmm0, %xmm3
  movsd %xmm3, (%rcx, %rax, 8)
  
  inc %r13
  jmp .loop_k_B
  
.next_j_B:
  inc %r12
  jmp .loop_j_B
  
.next_i_B:
  inc %r11
  jmp .loop_i_B
  
  # Update A from B
.update_A:
  mov $1, %r11  # i = 1
  
.loop_i_A:
  cmp %r9, %r11
  jg .next_tstep
  
  mov $1, %r12  # j = 1
  
.loop_j_A:
  cmp %r9, %r12
  jg .next_i_A
  
  mov $1, %r13  # k = 1
  
.loop_k_A:
  cmp %r9, %r13
  jg .next_j_A
  
  # Calculate index
  mov %r11, %rax
  imul %rsi, %rax
  add %r12, %rax
  imul %rsi, %rax
  add %r13, %rax
  
  # Load B[idx]
  movsd (%rcx, %rax, 8), %xmm0
  
  # D_i from B
  lea 0(%rax, %r8), %r10
  movsd (%rcx, %r10, 8), %xmm1
  mov %rax, %r10
  sub %r8, %r10
  movsd (%rcx, %r10, 8), %xmm2
  
  movsd %xmm1, %xmm3
  subsd %xmm0, %xmm3
  subsd %xmm0, %xmm3
  addsd %xmm2, %xmm3
  
  # D_j from B
  lea 0(%rax, %rsi), %r10
  movsd (%rcx, %r10, 8), %xmm1
  mov %rax, %r10
  sub %rsi, %r10
  movsd (%rcx, %r10, 8), %xmm2
  
  movsd %xmm1, %xmm4
  subsd %xmm0, %xmm4
  subsd %xmm0, %xmm4
  addsd %xmm2, %xmm4
  
  # D_k from B
  movsd 8(%rcx, %rax, 8), %xmm1
  movsd -8(%rcx, %rax, 8), %xmm2
  
  movsd %xmm1, %xmm5
  subsd %xmm0, %xmm5
  subsd %xmm0, %xmm5
  addsd %xmm2, %xmm5
  
  # Sum and apply
  addsd %xmm4, %xmm3
  addsd %xmm5, %xmm3
  mulsd %xmm7, %xmm3
  addsd %xmm0, %xmm3
  movsd %xmm3, (%rdx, %rax, 8)
  
  inc %r13
  jmp .loop_k_A
  
.next_j_A:
  inc %r12
  jmp .loop_j_A
  
.next_i_A:
  inc %r11
  jmp .loop_i_A
  
.next_tstep:
  dec %r15
  jnz .tstep_loop
  
.done:
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  ret
