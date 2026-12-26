    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    
    # Save arguments
    mov     %rdi, %r15          # tsteps
    mov     %rsi, %rbp          # n
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B
    
    # Compute n-2 (number of interior elements per dimension)
    lea     -2(%rsi), %r14      # r14 = n-2
    
    # Constants
    movsd   .LC0(%rip), %xmm8   # 6.0
    movsd   .LC1(%rip), %xmm9   # 0.125
    
    # Main loop over tsteps
.Ltloop:
    test    %r15, %r15
    jz      .Ldone
    dec     %r15
    
    # ---- First inner triple loop: B[i,j,k] = f(A) ----
    mov     $1, %rax            # i = 1
.Liloop1:
    cmp     %r14, %rax
    jg      .Ldone_i1
    
    mov     $1, %rbx            # j = 1
.Ljloop1:
    cmp     %r14, %rbx
    jg      .Ldone_j1
    
    mov     $1, %rcx            # k = 1
.Lkloop1:
    cmp     %r14, %rcx
    jg      .Ldone_k1
    
    # Compute index = (i*n + j)*n + k
    mov     %rax, %r8
    imul    %rbp, %r8           # i*n
    add     %rbx, %r8           # i*n + j
    imul    %rbp, %r8           # (i*n + j)*n
    add     %rcx, %r8           # + k
    lea     (,%r8,8), %r9       # *8 bytes
    
    # Load A[i,j,k] and neighbors
    # A[i+1,j,k] - offset (i+1)*n^2 + j*n + k = index + n^2
    mov     %r8, %r10
    mov     %rbp, %rdi
    imul    %rdi, %r10          # (i*n + j)*n + k
    add     %rdi, %r10          # + n for i+1
    # Wait, this is wrong. Need to be careful.
    
    # Let's recalculate: index = (i*n + j)*n + k
    # A[i+1,j,k] index = ((i+1)*n + j)*n + k = index + n^2
    # A[i-1,j,k] index = index - n^2
    # A[i,j+1,k] index = index + n
    # A[i,j-1,k] index = index - n
    # A[i,j,k+1] index = index + 1
    # A[i,j,k-1] index = index - 1
    
    mov     %r8, %r10
    mov     %rbp, %rdi
    imul    %rdi, %r10          # n^2 * i? No, this is wrong.
    
    # Actually let's just compute offsets directly
    mov     %rbp, %r10
    imul    %r10, %r10          # n^2
    mov     %r10, %r11          # n^2
    imul    %rbp, %r10          # n^3 - not what we want
    
    # Re-do properly:
    # index = (i*n + j)*n + k
    # We already have r8 = index
    # That's fine.
    
    # n^2 for i-offsets
    mov     %rbp, %r10
    imul    %r10, %r10          # n^2
    
    # A[i+1,j,k]
    lea     (%r8,%r10), %r11    # index + n^2
    movsd   (%r12,%r11,8), %xmm0
    
    # A[i-1,j,k]
    lea     (%r8,%r10), %r11
    sub     %r10, %r11          # index (should be subtract)
    # Actually just do: index - n^2
    mov     %r8, %r11
    sub     %r10, %r11
    movsd   (%r12,%r11,8), %xmm1
    
    # A[i,j+1,k] - index + n
    mov     %r8, %r11
    add     %rbp, %r11
    movsd   (%r12,%r11,8), %xmm2
    
    # A[i,j-1,k] - index - n
    mov     %r8, %r11
    sub     %rbp, %r11
    movsd   (%r12,%r11,8), %xmm3
    
    # A[i,j,k+1] - index + 1
    lea     1(%r8), %r11
    movsd   (%r12,%r11,8), %xmm4
    
    # A[i,j,k-1] - index - 1
    lea     -1(%r8), %r11
    movsd   (%r12,%r11,8), %xmm5
    
    # Center A[i,j,k]
    movsd   (%r12,%r8,8), %xmm6
    
    # Compute: 0.125*(sum of 6 neighbors - 6*center) + center
    vaddsd  %xmm0, %xmm1, %xmm7
    vaddsd  %xmm2, %xmm3, %xmm10
    vaddsd  %xmm4, %xmm5, %xmm11
    vaddsd  %xmm10, %xmm7, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm7   # sum of 6 neighbors
    
    vmulsd  %xmm6, %xmm8, %xmm10  # 6*center
    vsubsd  %xmm10, %xmm7, %xmm7  # sum - 6*center
    vmulsd  %xmm9, %xmm7, %xmm7   # * 0.125
    vaddsd  %xmm6, %xmm7, %xmm7   # + center
    
    # Store to B[i,j,k]
    movsd   %xmm7, (%r13,%r8,8)
    
    inc     %rcx
    jmp     .Lkloop1
.Ldone_k1:
    inc     %rbx
    jmp     .Ljloop1
.Ldone_j1:
    inc     %rax
    jmp     .Liloop1
.Ldone_i1:
    
    # ---- Second inner triple loop: A[i,j,k] = f(B) ----
    mov     $1, %rax            # i = 1
.Liloop2:
    cmp     %r14, %rax
    jg      .Ldone_i2
    
    mov     $1, %rbx            # j = 1
.Ljloop2:
    cmp     %r14, %rbx
    jg      .Ldone_j2
    
    mov     $1, %rcx            # k = 1
.Lkloop2:
    cmp     %r14, %rcx
    jg      .Ldone_k2
    
    # Compute index = (i*n + j)*n + k
    mov     %rax, %r8
    imul    %rbp, %r8           # i*n
    add     %rbx, %r8           # i*n + j
    imul    %rbp, %r8           # (i*n + j)*n
    add     %rcx, %r8           # + k
    
    # n^2 for i-offsets
    mov     %rbp, %r10
    imul    %r10, %r10          # n^2
    
    # B[i+1,j,k]
    mov     %r8, %r11
    add     %r10, %r11
    movsd   (%r13,%r11,8), %xmm0
    
    # B[i-1,j,k]
    mov     %r8, %r11
    sub     %r10, %r11
    movsd   (%r13,%r11,8), %xmm1
    
    # B[i,j+1,k]
    mov     %r8, %r11
    add     %rbp, %r11
    movsd   (%r13,%r11,8), %xmm2
    
    # B[i,j-1,k]
    mov     %r8, %r11
    sub     %rbp, %r11
    movsd   (%r13,%r11,8), %xmm3
    
    # B[i,j,k+1]
    lea     1(%r8), %r11
    movsd   (%r13,%r11,8), %xmm4
    
    # B[i,j,k-1]
    lea     -1(%r8), %r11
    movsd   (%r13,%r11,8), %xmm5
    
    # Center B[i,j,k]
    movsd   (%r13,%r8,8), %xmm6
    
    # Compute
    vaddsd  %xmm0, %xmm1, %xmm7
    vaddsd  %xmm2, %xmm3, %xmm10
    vaddsd  %xmm4, %xmm5, %xmm11
    vaddsd  %xmm10, %xmm7, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm7
    
    vmulsd  %xmm6, %xmm8, %xmm10
    vsubsd  %xmm10, %xmm7, %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    
    # Store to A[i,j,k]
    movsd   %xmm7, (%r12,%r8,8)
    
    inc     %rcx
    jmp     .Lkloop2
.Ldone_k2:
    inc     %rbx
    jmp     .Ljloop2
.Ldone_j2:
    inc     %rax
    jmp     .Liloop2
.Ldone_i2:
    
    jmp     .Ltloop
    
.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.LC0:   .double 6.0
.LC1:   .double 0.125
    .section .text
    .size heat3d, .-heat3d
