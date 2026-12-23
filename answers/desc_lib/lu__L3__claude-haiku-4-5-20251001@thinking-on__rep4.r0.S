.globl lu
lu:
    # rdi = n
    # rsi = A (pointer to doubles)
    # rdx = ipiv (pointer to longs)
    
    xor rax, rax      # return value
    test rdi, rdi
    jle .done
    
    xor r8, r8        # k = 0
    
.col_loop:
    cmp r8, rdi
    jge .done
    
    # Find pivot row p with max |A[p][k]|, p in [k, n)
    mov r9, r8        # p = k
    
    mov r10, r8
    imul r10, rdi
    add r10, r8       # r10 = k*n + k
    movsd xmm0, [rsi + r10*8]
    
    # Compute |A[k][k]|
    movsd xmm1, xmm0
    xorpd xmm2, xmm2
    comisd xmm1, xmm2
    jae .kpos
    subsd xmm2, xmm1
    movsd xmm1, xmm2
.kpos:
    
    mov r11, r8
    add r11, 1
    
.fploop:
    cmp r11, rdi
    jge .fpdone
    
    mov r10, r11
    imul r10, rdi
    add r10, r8
    movsd xmm0, [rsi + r10*8]
    
    # Compute |A[r11][k]|
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    comisd xmm2, xmm3
    jae .rpos
    subsd xmm3, xmm2
    movsd xmm2, xmm3
.rpos:
    
    comisd xmm2, xmm1
    jbe .fpcont
    
    movsd xmm1, xmm2
    mov r9, r11
    
.fpcont:
    add r11, 1
    jmp .fploop
    
.fpdone:
    # Check if pivot is zero
    xorpd xmm0, xmm0
    comisd xmm1, xmm0
    je .zpiv
    
    # Store pivot
    mov [rdx + r8*8], r9
    
    # Swap rows if needed
    cmp r9, r8
    je .noswap
    
    mov r10, r8
    imul r10, rdi
    mov r11, r9
    imul r11, rdi
    
    xor r12, r12
.swloop:
    cmp r12, rdi
    jge .noswap
    
    movsd xmm0, [rsi + r10*8 + r12*8]
    movsd xmm1, [rsi + r11*8 + r12*8]
    movsd [rsi + r11*8 + r12*8], xmm0
    movsd [rsi + r10*8 + r12*8], xmm1
    
    add r12, 1
    jmp .swloop
    
.noswap:
    # Divide column
    mov r10, r8
    imul r10, rdi
    add r10, r8
    movsd xmm0, [rsi + r10*8]  # A[k][k]
    
    mov r11, r8
    add r11, 1
    
.divloop:
    cmp r11, rdi
    jge .divdone
    
    mov r10, r11
    imul r10, rdi
    add r10, r8
    movsd xmm1, [rsi + r10*8]
    divsd xmm1, xmm0
    movsd [rsi + r10*8], xmm1
    
    add r11, 1
    jmp .divloop
    
.divdone:
    # Eliminate below: A[i][j] -= A[i][k] * A[k][j]
    mov r11, r8
    add r11, 1
    
.erow:
    cmp r11, rdi
    jge .edone
    
    mov r12, r8
    add r12, 1
    
.ecol:
    cmp r12, rdi
    jge .erow2
    
    mov r10, r11
    imul r10, rdi
    add r10, r8
    movsd xmm0, [rsi + r10*8]  # A[i][k]
    
    mov r10, r8
    imul r10, rdi
    add r10, r12
    movsd xmm1, [rsi + r10*8]  # A[k][j]
    
    mulsd xmm0, xmm1
    
    mov r10, r11
    imul r10, rdi
    add r10, r12
    movsd xmm1, [rsi + r10*8]  # A[i][j]
    
    subsd xmm1, xmm0
    movsd [rsi + r10*8], xmm1
    
    add r12, 1
    jmp .ecol
    
.erow2:
    add r11, 1
    jmp .erow
    
.edone:
    add r8, 1
    jmp .col_loop
    
.zpiv:
    mov rax, r8
    add rax, 1
    
.done:
    ret
