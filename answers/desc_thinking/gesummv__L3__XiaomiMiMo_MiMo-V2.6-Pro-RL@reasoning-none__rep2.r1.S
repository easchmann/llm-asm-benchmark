    .text
    .globl gesummv
gesummv:
    # Arguments:
    #   rdi: n (long)
    #   xmm0: alpha (double)
    #   xmm1: beta (double)
    #   rsi: A (const double*)
    #   rdx: B (const double*)
    #   rcx: tmp (double*)
    #   r8 : x (const double*)
    #   r9 : y (double*)

    # Ensure alignment of x (r8) for AVX2 loads if possible, but use unaligned loads to be safe.
    # Check if n >= 4
    cmp rdi, 4
    jl .Lscalar_init

    vmovupd ymm3, [rsi]      # A[0..3] (partial, actually loads 4 doubles)
    vmovupd ymm4, [r8]       # x[0..3] (partial)
    vmulpd ymm3, ymm3, ymm4  # A * x
    vbroadcastsd ymm2, xmm0  # alpha
    vmulpd ymm3, ymm3, ymm2  # alpha * A * x
    vmovupd [rcx], ymm3      # tmp[0..3] = ...

    # Instead of partial loads, we do full 4-element chunks, then handle remainder properly.
    # Let's do a clean horizontal loop:
    
.Lmain_loop_init:
    mov rax, 0               # i (index 0..n-1)
    mov r10, rdi             # n (restored)
    shr r10, 2               # n/4  (number of vector chunks)
    shl r10, 2               # r10 = (n/4)*4  (vector limit)
    
    vbroadcastsd ymm5, xmm0  # alpha
    vbroadcastsd ymm6, xmm1  # beta

.Lmain_loop:
    cmp rax, r10
    jge .Ltail_loop
    
    # Load A[i..i+3]
    vmovupd ymm2, [rsi + rax * 8]
    
    # Load x[i..i+3]
    vmovupd ymm3, [r8 + rax * 8]
    
    # tmp[i..i+3] = alpha * A[i..i+3] * x[i..i+3]
    vmulpd ymm2, ymm2, ymm3
    vmulpd ymm2, ymm2, ymm5
    vmovupd [rcx + rax * 8], ymm2
    
    # Load B[i..i+3]
    vmovupd ymm4, [rdx + rax * 8]
    
    # calc beta * B * x
    vmulpd ymm4, ymm4, ymm3
    vmulpd ymm4, ymm4, ymm6
    
    # y = tmp + (beta * B * x)
    vaddpd ymm4, ymm4, ymm2
    vmovupd [r9 + rax * 8], ymm4
    
    add rax, 4
    jmp .Lmain_loop

.Ltail_loop:
    cmp rax, rdi
    jge .Ldone
    
    # Load A[i]
    movsd xmm2, [rsi + rax * 8]
    # Load x[i]
    movsd xmm3, [r8 + rax * 8]
    
    # tmp[i] = alpha * A[i] * x[i]
    mulsd xmm2, xmm3
    mulsd xmm2, xmm0
    movsd [rcx + rax * 8], xmm2
    
    # Load B[i]
    movsd xmm4, [rdx + rax * 8]
    
    # calc beta * B[i] * x[i]
    mulsd xmm4, xmm3
    mulsd xmm4, xmm1
    
    # y[i] = tmp[i] + (beta * B[i] * x[i])
    addsd xmm4, xmm2
    movsd [r9 + rax * 8], xmm4
    
    add rax, 1
    jmp .Ltail_loop

.Ldone:
    vzeroupper
    ret

.Lscalar_init:
    # Handle n < 4 as pure scalar
    mov rax, 0
    jmp .Ltail_loop

