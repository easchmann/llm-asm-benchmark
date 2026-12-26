.globl trmm
.align 16
trmm:
  push rbp
  mov rbp, rsp
  push r12
  
  # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
  # Compute B = alpha * A^T * B
  # where A is unit lower triangular (diagonal = 1, only lower part stored)
  
  xor rax, rax        # i = 0
  
.L_i_loop:
  cmp rax, rdi
  jge .L_i_done
  
  # Compute base address for row i of B: rcx + i*n*8
  mov r10, rax
  imul r10, rsi
  shl r10, 3
  add r10, rcx
  
  # First: multiply B[i,j] by alpha for all j
  xor r8, r8          # j = 0
  
  # Prepare alpha as a vector for AVX operations
  vbroadcastsd ymm5, xmm0
  
.L_j1_loop:
  # Check if we can do 4-element AVX operation
  mov r9, rsi
  sub r9, r8          # remaining columns
  cmp r9, 4
  jl .L_j1_scalar
  
  # Process 4 columns with AVX
  vmovupd ymm1, [r10 + r8*8]
  vmulpd ymm1, ymm1, ymm5
  vmovupd [r10 + r8*8], ymm1
  
  add r8, 4
  jmp .L_j1_loop
  
.L_j1_scalar:
  cmp r8, rsi
  jge .L_j1_done
  
  # Process remaining columns with scalar operations
  movsd xmm1, [r10 + r8*8]
  mulsd xmm1, xmm0
  movsd [r10 + r8*8], xmm1
  
  inc r8
  jmp .L_j1_scalar
  
.L_j1_done:
  
  # Second: add contributions from rows k > i
  lea r11, [rax + 1]  # k = i+1
  
.L_k_loop:
  cmp r11, rdi
  jge .L_k_done
  
  # Get A[k,i] at offset: rdx + (k*m + i)*8
  mov r9, r11
  imul r9, rdi
  add r9, rax
  shl r9, 3
  
  movsd xmm1, [rdx + r9]
  mulsd xmm1, xmm0    # xmm1 = alpha * A[k,i]
  
  # Compute base address for row k of B: rcx + k*n*8
  mov r9, r11
  imul r9, rsi
  shl r9, 3
  add r9, rcx
  
  # Prepare factor as a vector
  vbroadcastsd ymm6, xmm1
  
  # Add factor * B[k,j] to B[i,j] for all j
  xor r8, r8
  
.L_j2_loop:
  # Check if we can do 4-element AVX operation
  mov r12, rsi
  sub r12, r8         # remaining columns
  cmp r12, 4
  jl .L_j2_scalar
  
  # Process 4 columns with AVX
  vmovupd ymm2, [r9 + r8*8]
  vmovupd ymm3, [r10 + r8*8]
  vmulpd ymm2, ymm2, ymm6
  vaddpd ymm3, ymm3, ymm2
  vmovupd [r10 + r8*8], ymm3
  
  add r8, 4
  jmp .L_j2_loop
  
.L_j2_scalar:
  cmp r8, rsi
  jge .L_j2_done
  
  # Process remaining columns with scalar operations
  movsd xmm2, [r9 + r8*8]
  mulsd xmm2, xmm1
  movsd xmm3, [r10 + r8*8]
  addsd xmm3, xmm2
  movsd [r10 + r8*8], xmm3
  
  inc r8
  jmp .L_j2_scalar
  
.L_j2_done:
  
  inc r11
  jmp .L_k_loop
  
.L_k_done:
  
  inc rax
  jmp .L_i_loop
  
.L_i_done:
  
  pop r12
  pop rbp
  ret
