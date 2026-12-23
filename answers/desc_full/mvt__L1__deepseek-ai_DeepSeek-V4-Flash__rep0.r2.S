    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # alignment

    # Args: n=%rdi, x1=%rsi, x2=%rdx, y_1=%rcx, y_2=%r8, A=%r9

    mov %rdi, %r10         # r10 = n
    test %r10, %r10
    jle .done              # if n <= 0, return

    # Save x2 pointer in rbx (callee-saved)
    mov %rdx, %rbx

    # ---- First loop: x1[i] += sum_j A[i][j] * y_1[j]
    xor %r11, %r11         # i = 0
.row_loop:
    mov %r11, %rax
    imul %r10, %rax        # rax = i*n
    lea (%r9,%rax,8), %r12 # r12 = &A[i][0]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    xor %r13, %r13         # j = 0
    mov %r10, %r14         # remaining = n
    
    # Process in chunks of 4
.row_chunk_loop:
    cmp $4, %r14
    jl .row_remainder
    vmovupd (%r12,%r13,8), %ymm2
    vmovupd (%rcx,%r13,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0   # ymm0 += ymm2 * ymm3 (A[i][j] * y_1[j])
    add $4, %r13
    sub $4, %r14
    jmp .row_chunk_loop
    
.row_remainder:
    cmp $0, %r14
    je .row_done
    # Scalar remainder
    movsd (%r12,%r13,8), %xmm2
    mulsd (%rcx,%r13,8), %xmm2
    addsd %xmm2, %xmm0
    inc %r13
    dec %r14
    jmp .row_remainder

.row_done:
    # Horizontal add of ymm0 (sum 4 doubles)
    vextractf128 $1, %ymm0, %xmm1    # get upper 2 doubles
    vaddpd %xmm0, %xmm1, %xmm0       # add to lower 2 doubles
    # Now xmm0 has [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = [a1+a3, (garbage)]
    vaddsd %xmm1, %xmm0, %xmm0       # xmm0 lower = (a0+a2) + (a1+a3)
    # Now xmm0[0] = total sum. Need to clear upper bits.
    vzeroupper
    
    # x1[i] += result
    movsd (%rsi,%r11,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%r11,8)
    
    inc %r11
    cmp %r10, %r11
    jl .row_loop

    # ---- Second loop: x2[i] += sum_j A[j][i] * y_2[j]
    # x2 is in rbx
    xor %r11, %r11         # i = 0 (column index)
.col_outer:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r13, %r13         # j = 0
    
.col_inner:
    cmp %r10, %r13
    jge .col_done
    # Compute A[j][i] address
    mov %r13, %rax
    imul %r10, %rax        # rax = j*n
    lea (%r9,%rax,8), %r12 # r12 = &A[j][0]
    movsd (%r12,%r11,8), %xmm2
    mulsd (%r8,%r13,8), %xmm2
    addsd %xmm2, %xmm0
    inc %r13
    jmp .col_inner
    
.col_done:
    # x2[i] += result
    movsd (%rbx,%r11,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r11,8)
    
    inc %r11
    cmp %r10, %r11
    jl .col_outer

.done:
    # Epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mvt, .-mvt
