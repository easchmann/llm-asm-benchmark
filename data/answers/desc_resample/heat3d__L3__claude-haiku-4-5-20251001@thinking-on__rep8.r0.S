.globl heat3d
heat3d:
  # rdi = tsteps
  # rsi = n
  # rdx = A (pointer to array)
  # rcx = B (pointer to array)
  
  push %rbp
  mov %rsp, %rbp
  
  # Compute n^2 and store it
  mov %rsi, %rax
  imul %rsi, %rax      # rax = n^2
  
  # Save callee-saved registers
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # r8 = n^2
  mov %rax, %r8
  
  # Main loop for tsteps
  xor %r9, %r9         # t = 0
.Ltsteps_loop:
  cmp %rdi, %r9        # if t >= tsteps, exit
  jge .Ldone_tsteps
  
  # First pass: update B from A
  mov $1, %r10         # i = 1
.Li_1_loop:
  mov %rsi, %r11
  sub $2, %r11         # r11 = n - 2
  cmp %r11, %r10
  jg .Li_1_done
  
  mov $1, %r12         # j = 1
.Lj_1_loop:
  cmp %r11, %r12
  jg .Lj_1_done
  
  # Compute base index (i*n + j)*n
  mov %r10, %rax
  imul %rsi, %rax
  add %r12, %rax
  imul %rsi, %rax      # rax = (i*n + j)*n
  
  mov $1, %r13         # k = 1
.Lk_1_loop:
  cmp %r11, %r13
  jg .Lk_1_done
  
  # Current index = rax + r13
  mov %rax, %r14
  add %r13, %r14
  
  # Load center value A[idx]
  movsd (%rdx, %r14, 8), %xmm0
  
  # Compute neighbors sum
  xorpd %xmm1, %xmm1
  
  # Add A[idx-1]
  mov %r14, %r15
  dec %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Add A[idx+1]
  mov %r14, %r15
  inc %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Add A[idx-n]
  mov %r14, %r15
  sub %rsi, %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Add A[idx+n]
  mov %r14, %r15
  add %rsi, %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Add A[idx-n^2]
  mov %r14, %r15
  sub %r8, %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Add A[idx+n^2]
  mov %r14, %r15
  add %r8, %r15
  addsd (%rdx, %r15, 8), %xmm1
  
  # Compute laplacian = neighbors - 6*A[idx]
  movsd %xmm0, %xmm2
  movsd const_6(%rip), %xmm3
  mulsd %xmm3, %xmm2
  subsd %xmm2, %xmm1
  
  # B[idx] = A[idx] + 0.125 * laplacian
  movsd %xmm1, %xmm2
  movsd const_0_125(%rip), %xmm3
  mulsd %xmm3, %xmm2
  addsd %xmm2, %xmm0
  
  movsd %xmm0, (%rcx, %r14, 8)
  
  inc %r13
  jmp .Lk_1_loop
.Lk_1_done:
  inc %r12
  jmp .Lj_1_loop
.Lj_1_done:
  inc %r10
  jmp .Li_1_loop
.Li_1_done:
  
  # Second pass: update A from B
  mov $1, %r10         # i = 1
.Li_2_loop:
  mov %rsi, %r11
  sub $2, %r11         # r11 = n - 2
  cmp %r11, %r10
  jg .Li_2_done
  
  mov $1, %r12         # j = 1
.Lj_2_loop:
  cmp %r11, %r12
  jg .Lj_2_done
  
  # Compute base index (i*n + j)*n
  mov %r10, %rax
  imul %rsi, %rax
  add %r12, %rax
  imul %rsi, %rax
  
  mov $1, %r13         # k = 1
.Lk_2_loop:
  cmp %r11, %r13
  jg .Lk_2_done
  
  # Current index = rax + r13
  mov %rax, %r14
  add %r13, %r14
  
  # Load center value B[idx]
  movsd (%rcx, %r14, 8), %xmm0
  
  # Compute neighbors sum
  xorpd %xmm1, %xmm1
  
  # Add B[idx-1]
  mov %r14, %r15
  dec %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Add B[idx+1]
  mov %r14, %r15
  inc %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Add B[idx-n]
  mov %r14, %r15
  sub %rsi, %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Add B[idx+n]
  mov %r14, %r15
  add %rsi, %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Add B[idx-n^2]
  mov %r14, %r15
  sub %r8, %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Add B[idx+n^2]
  mov %r14, %r15
  add %r8, %r15
  addsd (%rcx, %r15, 8), %xmm1
  
  # Compute laplacian = neighbors - 6*B[idx]
  movsd %xmm0, %xmm2
  movsd const_6(%rip), %xmm3
  mulsd %xmm3, %xmm2
  subsd %xmm2, %xmm1
  
  # A[idx] = B[idx] + 0.125 * laplacian
  movsd %xmm1, %xmm2
  movsd const_0_125(%rip), %xmm3
  mulsd %xmm3, %xmm2
  addsd %xmm2, %xmm0
  
  movsd %xmm0, (%rdx, %r14, 8)
  
  inc %r13
  jmp .Lk_2_loop
.Lk_2_done:
  inc %r12
  jmp .Lj_2_loop
.Lj_2_done:
  inc %r10
  jmp .Li_2_loop
.Li_2_done:
  
  inc %r9
  jmp .Ltsteps_loop
.Ldone_tsteps:
  
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  
  mov %rbp, %rsp
  pop %rbp
  ret

.section .rodata
.align 8
const_0_125:
  .double 0.125
.align 8
const_6:
  .double 6.0
