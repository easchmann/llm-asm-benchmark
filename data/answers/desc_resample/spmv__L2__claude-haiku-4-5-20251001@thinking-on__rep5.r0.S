.globl spmv
spmv:
  # Arguments (System V x86-64 calling convention):
  # rdi = nrows
  # rsi = ncols (unused)
  # rdx = rowptr
  # rcx = col
  # r8 = val
  # r9 = x
  # [rsp+8] = y (7th argument on stack)
  
  mov r10, [rsp + 8]          # r10 = y pointer
  xor r11, r11                # r11 = row index i
  
.L_row_loop:
  cmp r11, rdi                # if i >= nrows
  jge .L_done                 # exit
  
  pxor xmm0, xmm0             # xmm0 = 0 (accumulator)
  
  mov rax, [rdx + r11*8]      # rax = rowptr[i]
  mov r12, [rdx + r11*8 + 8]  # r12 = rowptr[i+1]
  
  cmp rax, r12                # if rowptr[i] >= rowptr[i+1]
  jge .L_store                # (empty row), skip element loop
  
.L_elem_loop:
  mov r13, [rcx + rax*8]      # r13 = col[rax]
  movsd xmm1, [r8 + rax*8]    # xmm1 = val[rax]
  movsd xmm2, [r9 + r13*8]    # xmm2 = x[col[rax]]
  
  mulsd xmm1, xmm2            # xmm1 = val[rax] * x[col[rax]]
  addsd xmm0, xmm1            # accumulator += xmm1
  
  inc rax                      # next element in row
  cmp rax, r12                 # if element_idx < end
  jl .L_elem_loop              # continue
  
.L_store:
  movsd [r10 + r11*8], xmm0   # y[i] = accumulator
  
  inc r11                      # next row
  jmp .L_row_loop
  
.L_done:
  ret
