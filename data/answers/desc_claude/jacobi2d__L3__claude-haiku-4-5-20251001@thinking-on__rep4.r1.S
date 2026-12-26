.section .rodata
jacobi_coeff: .double 0.2

.text
.globl jacobi2d

jacobi2d:
  push %r12
  
  movsd jacobi_coeff(%rip), %xmm0
  xor %rax, %rax
  
tstep_loop:
  cmp %rdi, %rax
  jge done
  
  mov $1, %r8
  mov %rsi, %r9
  dec %r9
  
i_loop_ab:
  cmp %r9, %r8
  jge b_to_a
  
  mov $1, %r10
  
j_loop_ab:
  cmp %r9, %r10
  jge next_i_ab
  
  mov %r8, %r11
  imul %rsi, %r11
  add %r10, %r11
  
  movsd (%rdx,%r11,8), %xmm1
  
  mov %r11, %r12
  dec %r12
  addsd (%rdx,%r12,8), %xmm1
  
  mov %r11, %r12
  inc %r12
  addsd (%rdx,%r12,8), %xmm1
  
  mov %r11, %r12
  sub %rsi, %r12
  addsd (%rdx,%r12,8), %xmm1
  
  mov %r11, %r12
  add %rsi, %r12
  addsd (%rdx,%r12,8), %xmm1
  
  mulsd %xmm0, %xmm1
  movsd %xmm1, (%rcx,%r11,8)
  
  inc %r10
  jmp j_loop_ab
  
next_i_ab:
  inc %r8
  jmp i_loop_ab
  
b_to_a:
  mov $1, %r8
  
i_loop_ba:
  cmp %r9, %r8
  jge next_tstep
  
  mov $1, %r10
  
j_loop_ba:
  cmp %r9, %r10
  jge next_i_ba
  
  mov %r8, %r11
  imul %rsi, %r11
  add %r10, %r11
  
  movsd (%rcx,%r11,8), %xmm1
  
  mov %r11, %r12
  dec %r12
  addsd (%rcx,%r12,8), %xmm1
  
  mov %r11, %r12
  inc %r12
  addsd (%rcx,%r12,8), %xmm1
  
  mov %r11, %r12
  sub %rsi, %r12
  addsd (%rcx,%r12,8), %xmm1
  
  mov %r11, %r12
  add %rsi, %r12
  addsd (%rcx,%r12,8), %xmm1
  
  mulsd %xmm0, %xmm1
  movsd %xmm1, (%rdx,%r11,8)
  
  inc %r10
  jmp j_loop_ba
  
next_i_ba:
  inc %r8
  jmp i_loop_ba
  
next_tstep:
  inc %rax
  jmp tstep_loop
  
done:
  pop %r12
  ret
