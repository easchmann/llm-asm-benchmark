.text
.globl mm3

mm3:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  
  # Allocate space for local variables: ni, nj, nk, nl, nm
  sub rsp, 40
  
  # Save dimension arguments to stack
  mov [rsp+0], rdi   # ni
  mov [rsp+8], rsi   # nj
  mov [rsp+16], rdx  # nk
  mov [rsp+24], rcx  # nl
  mov [rsp+32], r8   # nm
  
  # Load matrix pointers into registers
  mov r10, [rbp+16]  # A
  mov r11, [rbp+24]  # B
  mov r12, [rbp+32]  # F
  mov r13, [rbp+40]  # C
  mov r14, [rbp+48]  # D
  mov r15, [rbp+56]  # G
  # E is already in r9
  
  # ===== STEP 1: E = A * B =====
  xor eax, eax       # i = 0
.L1_loop_i:
  mov ecx, [rsp+0]   # load ni
  cmp eax, ecx
  jge .L1_i_done
  
  xor ebx, ebx       # j = 0
.L1_loop_j:
  mov ecx, [rsp+8]   # load nj
  cmp ebx, ecx
  jge .L1_j_done
  
  pxor xmm0, xmm0    # accumulator = 0.0
  xor edx, edx       # k = 0
.L1_loop_k:
  mov ecx, [rsp+16]  # load nk
  cmp edx, ecx
  jge .L1_k_done
  
  # E[i,j] = sum A[i,k] * B[k,j]
  # Load A[i*nk+k]
  mov r8d, eax
  mov ecx, [rsp+16]  # nk
  imul r8d, ecx
  add r8d, edx
  movsd xmm1, [r10 + r8*8]
  
  # Load B[k*nj+j]
  mov r8d, edx
  mov ecx, [rsp+8]   # nj
  imul r8d, ecx
  add r8d, ebx
  movsd xmm2, [r11 + r8*8]
  
  mulsd xmm1, xmm2
  addsd xmm0, xmm1
  
  inc edx
  jmp .L1_loop_k
  
.L1_k_done:
  # Store E[i*nj+j]
  mov r8d, eax
  mov ecx, [rsp+8]   # nj
  imul r8d, ecx
  add r8d, ebx
  movsd [r9 + r8*8], xmm0
  
  inc ebx
  jmp .L1_loop_j
  
.L1_j_done:
  inc eax
  jmp .L1_loop_i
  
.L1_i_done:
  
  # ===== STEP 2: F = C * D =====
  xor eax, eax       # j = 0
.L2_loop_j:
  mov ecx, [rsp+8]   # load nj
  cmp eax, ecx
  jge .L2_j_done
  
  xor ebx, ebx       # l = 0
.L2_loop_l:
  mov ecx, [rsp+24]  # load nl
  cmp ebx, ecx
  jge .L2_l_done
  
  pxor xmm0, xmm0    # accumulator = 0.0
  xor edx, edx       # m = 0
.L2_loop_m:
  mov ecx, [rsp+32]  # load nm
  cmp edx, ecx
  jge .L2_m_done
  
  # F[j,l] = sum C[j,m] * D[m,l]
  # Load C[j*nm+m]
  mov r8d, eax
  mov ecx, [rsp+32]  # nm
  imul r8d, ecx
  add r8d, edx
  movsd xmm1, [r13 + r8*8]
  
  # Load D[m*nl+l]
  mov r8d, edx
  mov ecx, [rsp+24]  # nl
  imul r8d, ecx
  add r8d, ebx
  movsd xmm2, [r14 + r8*8]
  
  mulsd xmm1, xmm2
  addsd xmm0, xmm1
  
  inc edx
  jmp .L2_loop_m
  
.L2_m_done:
  # Store F[j*nl+l]
  mov r8d, eax
  mov ecx, [rsp+24]  # nl
  imul r8d, ecx
  add r8d, ebx
  movsd [r12 + r8*8], xmm0
  
  inc ebx
  jmp .L2_loop_l
  
.L2_l_done:
  inc eax
  jmp .L2_loop_j
  
.L2_j_done:
  
  # ===== STEP 3: G = E * F =====
  xor eax, eax       # i = 0
.L3_loop_i:
  mov ecx, [rsp+0]   # load ni
  cmp eax, ecx
  jge .L3_i_done
  
  xor ebx, ebx       # l = 0
.L3_loop_l:
  mov ecx, [rsp+24]  # load nl
  cmp ebx, ecx
  jge .L3_l_done
  
  pxor xmm0, xmm0    # accumulator = 0.0
  xor edx, edx       # j = 0
.L3_loop_j:
  mov ecx, [rsp+8]   # load nj
  cmp edx, ecx
  jge .L3_j_done
  
  # G[i,l] = sum E[i,j] * F[j,l]
  # Load E[i*nj+j]
  mov r8d, eax
  mov ecx, [rsp+8]   # nj
  imul r8d, ecx
  add r8d, edx
  movsd xmm1, [r9 + r8*8]
  
  # Load F[j*nl+l]
  mov r8d, edx
  mov ecx, [rsp+24]  # nl
  imul r8d, ecx
  add r8d, ebx
  movsd xmm2, [r12 + r8*8]
  
  mulsd xmm1, xmm2
  addsd xmm0, xmm1
  
  inc edx
  jmp .L3_loop_j
  
.L3_j_done:
  # Store G[i*nl+l]
  mov r8d, eax
  mov ecx, [rsp+24]  # nl
  imul r8d, ecx
  add r8d, ebx
  movsd [r15 + r8*8], xmm0
  
  inc ebx
  jmp .L3_loop_l
  
.L3_l_done:
  inc eax
  jmp .L3_loop_i
  
.L3_i_done:
  
  add rsp, 40
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret
