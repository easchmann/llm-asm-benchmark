.section .text
.global bicg
.type bicg, @function
bicg:
    # Prologue: save arguments to callee-saved registers
    # Arguments: RDI=m, RSI=n, RDX=A, RCX=s, R8=q, R9=p, [RSP+8]=r
    # Must save n (RSI) before overwriting RSI with r
    mov     %rsi, %r13            # save n to r13
    mov     8(%rsp), %rsi         # load r from stack to rsi (7th arg)
    
    mov     %rdi, %r12            # m -> r12
    mov     %rdx, %r14            # A -> r14
    mov     %rcx, %r15            # s -> r15
    mov     %r8,  %rbx            # q -> rbx
    mov     %r9,  %rbp            # p -> rbp
    
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Pre-computations
    mov     %r12, %r10            # m
    shr     $2, %r10              # m4 = m / 4
    mov     %r12, %r11
    and     $3, %r11              # rem = m % 4
    mov     %r12, %r9
    shl     $3, %r9               # m8 = m * 8 (byte stride)
    
    mov     %r14, %r8             # current row pointer = A
    xor     %rdi, %rdi            # i = 0
    
    # Zero vector register
    vxorps  %ymm0, %ymm0, %ymm0
    
    # Zero s[0..m-1] - vector part
    test    %r10, %r10
    jz      .zero_vec_done
    mov     %r10, %rcx            # m4
    xor     %rdx, %rdx            # byte offset = 0
.zero_vec_loop:
    vmovupd %ymm0, (%r15,%rdx)    # store 4 zeros to s
    add     $32, %rdx
    dec     %rcx
    jnz     .zero_vec_loop
.zero_vec_done:
    
    # Zero s[0..m-1] - scalar remainder
    test    %r11, %r11
    jz      .zero_scalar_done
    mov     %r11, %rcx            # rem
.zero_scalar_loop:
    movq    $0, (%r15,%rdx)       # store scalar zero
    add     $8, %rdx
    dec     %rcx
    jnz     .zero_scalar_loop
.zero_scalar_done:
    
    # Outer loop over rows i = 0 .. n-1
.outer_loop:
    cmp     %r13, %rdi
    jge     .outer_done
    
    # Broadcast r[i] to YMM1
    vmovsd  (%rsi,%rdi,8), %xmm1      # load r[i]
    vbroadcastsd %xmm1, %ymm1         # YMM1 = {r[i], r[i], r[i], r[i]}
    
    # Zero q accumulator (YMM2) and scalar remainder accumulator (XMM3)
    vxorps  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar q remainder = 0
    
    # Inner loop over columns - vector part
    test    %r10, %r10
    jz      .inner_vec_done
    mov     %r10, %rcx            # m4
    xor     %rdx, %rdx            # byte offset = 0
.inner_vec_loop:
    vmovupd (%r8,%rdx), %ymm3     # load A[i, j..j+3]
    vmovupd (%rbp,%rdx), %ymm4    # load p[j..j+3]
    
    # q[i] += A * p
    vmulpd  %ymm3, %ymm4, %ymm4   # ymm4 = A * p
    vaddpd  %ymm4, %ymm2, %ymm2   # accumulate in ymm2
    
    # s[j..j+3] += r[i] * A[i, j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm3   # ymm3 = r[i] * A
    vaddpd  (%r15,%rdx), %ymm3, %ymm3  # add current s
    vmovupd %ymm3, (%r15,%rdx)    # store updated s
    
    add     $32, %rdx
    dec     %rcx
    jnz     .inner_vec_loop
.inner_vec_done:
    
    # Scalar remainder loop
    test    %r11, %r11
    jz      .inner_scalar_done
    mov     %r11, %rcx            # rem
.inner_scalar_loop:
    # q[i] += A * p
    vmovsd  (%r8,%rdx), %xmm4     # A_elem
    vmovsd  (%rbp,%rdx), %xmm5    # p_elem
    vmulsd  %xmm4, %xmm5, %xmm4   # A_elem * p_elem
    vaddsd  %xmm4, %xmm3, %xmm3   # scalar q accumulation
    
    # s += r[i] * A
    vmovsd  (%r8,%rdx), %xmm4     # A_elem (reload)
    vmovsd  (%r15,%rdx), %xmm5    # s_elem
    vmulsd  %xmm1, %xmm4, %xmm4   # r[i] * A_elem (xmm1 low 64 = r[i])
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rdx)    # store updated s
    
    add     $8, %rdx
    dec     %rcx
    jnz     .inner_scalar_loop
.inner_scalar_done:
    
    # Horizontal reduction of q[i] and store
    vextractf128 $1, %ymm2, %xmm4     # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2       # add high to low -> 2 doubles
    vhaddpd %xmm2, %xmm2, %xmm2       # sum the two doubles
    vaddsd  %xmm3, %xmm2, %xmm2       # add scalar remainder
    
    # Store q[i]
    vmovsd  %xmm2, (%rbx,%rdi,8)
    
    # Advance to next row
    inc     %rdi
    add     %r9, %r8              # current row pointer += m8
    jmp     .outer_loop
.outer_done:
    
    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size bicg, .-bicg
