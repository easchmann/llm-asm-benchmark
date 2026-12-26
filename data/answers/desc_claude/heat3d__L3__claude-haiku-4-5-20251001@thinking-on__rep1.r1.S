.globl heat3d
heat3d:
  # Arguments:
  # rdi = tsteps, rsi = n, rdx = A, rcx = B
  
  # Save callee-saved registers
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # Save arguments to callee-saved registers
  mov %rdi, %r12      # r12 = tsteps
  mov %rsi, %r13      # r13 = n
  mov %rdx, %r14      # r14 = A
  mov %rcx, %r15      # r15 = B
  
  # Precompute 0.125 in xmm5 using bit pattern
  movabs $0x3fc0000000000000, %rax   # bit pattern of 0.125
  movq %rax, %xmm5                   # move to xmm5
  
  # Pre-compute n*n (stride for i-dimension in elements)
  mov %r13, %r8
  imul %r13, %r8      # r8 = n*n
  
  xor %rbx, %rbx      # rbx = tstep counter
  
.Ltstep_loop:
  cmp %r12, %rbx
  jge .Ldone
  
  # ===== Pass 1: A -> B =====
  mov $1, %r11        # i = 1
.Li_loop1:
  lea -1(%r13), %rax  # rax = n-1
  cmp %rax, %r11
  jge .Li_loop1_end
  
  mov $1, %r10        # j = 1
.Lj_loop1:
  cmp %rax, %r10
  jge .Lj_loop1_end
  
  mov $1, %rcx        # k = 1
.Lk_loop1:
  cmp %rax, %rcx
  jge .Lk_loop1_end
  
  # Calculate index: idx = (i*n + j)*n + k
  mov %r11, %r9
  imul %r13, %r9      # r9 = i*n
  add %r10, %r9       # r9 = i*n + j
  imul %r13, %r9      # r9 = (i*n+j)*n
  add %rcx, %r9       # r9 = (i*n+j)*n+k
  
  # Load A[idx]
  movsd (%r14,%r9,8), %xmm0
  
  # Setup strides
  mov %r8, %rdx       # rdx = n*n (for i neighbors)
  mov %r13, %rsi      # rsi = n (for j neighbors)
  
  # d²/di²: (A[i-1,j,k] + A[i+1,j,k]) - 2*A[i,j,k]
  mov %r9, %rax
  sub %rdx, %rax
  movsd (%r14,%rax,8), %xmm1
  
  mov %r9, %rax
  add %rdx, %rax
  addsd (%r14,%rax,8), %xmm1
  
  movsd %xmm0, %xmm2
  addsd %xmm2, %xmm2
  subsd %xmm2, %xmm1
  
  # d²/dj²: (A[i,j-1,k] + A[i,j+1,k]) - 2*A[i,j,k]
  mov %r9, %rax
  sub %rsi, %rax
  movsd (%r14,%rax,8), %xmm2
  
  mov %r9, %rax
  add %rsi, %rax
  addsd (%r14,%rax,8), %xmm2
  
  movsd %xmm0, %xmm3
  addsd %xmm3, %xmm3
  subsd %xmm3, %xmm2
  
  # d²/dk²: (A[i,j,k-1] + A[i,j,k+1]) - 2*A[i,j,k]
  mov %r9, %rax
  sub $1, %rax
  movsd (%r14,%rax,8), %xmm3
  
  mov %r9, %rax
  add $1, %rax
  addsd (%r14,%rax,8), %xmm3
  
  movsd %xmm0, %xmm4
  addsd %xmm4, %xmm4
  subsd %xmm4, %xmm3
  
  # Sum laplacian components
  addsd %xmm2, %xmm1
  addsd %xmm3, %xmm1
  
  # Multiply by 0.125
  mulsd %xmm5, %xmm1
  
  # B[idx] = A[idx] + 0.125*laplacian
  addsd %xmm1, %xmm0
  movsd %xmm0, (%r15,%r9,8)
  
  inc %rcx
  jmp .Lk_loop1
.Lk_loop1_end:
  inc %r10
  jmp .Lj_loop1
.Lj_loop1_end:
  inc %r11
  jmp .Li_loop1
.Li_loop1_end:
  
  # ===== Pass 2: B -> A =====
  mov $1, %r11        # i = 1
.Li_loop2:
  lea -1(%r13), %rax
  cmp %rax, %r11
  jge .Li_loop2_end
  
  mov $1, %r10        # j = 1
.Lj_loop2:
  cmp %rax, %r10
  jge .Lj_loop2_end
  
  mov $1, %rcx        # k = 1
.Lk_loop2:
  cmp %rax, %rcx
  jge .Lk_loop2_end
  
  # Calculate index
  mov %r11, %r9
  imul %r13, %r9
  add %r10, %r9
  imul %r13, %r9
  add %rcx, %r9
  
  # Load B[idx]
  movsd (%r15,%r9,8), %xmm0
  
  mov %r8, %rdx
  mov %r13, %rsi
  
  # d²/di²
  mov %r9, %rax
  sub %rdx, %rax
  movsd (%r15,%rax,8), %xmm1
  
  mov %r9, %rax
  add %rdx, %rax
  addsd (%r15,%rax,8), %xmm1
  
  movsd %xmm0, %xmm2
  addsd %xmm2, %xmm2
  subsd %xmm2, %xmm1
  
  # d²/dj²
  mov %r9, %rax
  sub %rsi, %rax
  movsd (%r15,%rax,8), %xmm2
  
  mov %r9, %rax
  add %rsi, %rax
  addsd (%r15,%rax,8), %xmm2
  
  movsd %xmm0, %xmm3
  addsd %xmm3, %xmm3
  subsd %xmm3, %xmm2
  
  # d²/dk²
  mov %r9, %rax
  sub $1, %rax
  movsd (%r15,%rax,8), %xmm3
  
  mov %r9, %rax
  add $1, %rax
  addsd (%r15,%rax,8), %xmm3
  
  movsd %xmm0, %xmm4
  addsd %xmm4, %xmm4
  subsd %xmm4, %xmm3
  
  # Sum laplacian
  addsd %xmm2, %xmm1
  addsd %xmm3, %xmm1
  
  # Multiply by 0.125
  mulsd %xmm5, %xmm1
  
  # A[idx] = B[idx] + 0.125*laplacian
  addsd %xmm1, %xmm0
  movsd %xmm0, (%r14,%r9,8)
  
  inc %rcx
  jmp .Lk_loop2
.Lk_loop2_end:
  inc %r10
  jmp .Lj_loop2
.Lj_loop2_end:
  inc %r11
  jmp .Li_loop2
.Li_loop2_end:
  
  inc %rbx
  jmp .Ltstep_loop
  
.Ldone:
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  ret
