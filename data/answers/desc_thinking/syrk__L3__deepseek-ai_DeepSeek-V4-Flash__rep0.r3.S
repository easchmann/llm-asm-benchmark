    .text
    .globl syrk
    .type syrk, @function

syrk:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rdx = C, rcx = A
    
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r15              # n
    mov     %rsi, %r14              # m
    mov     %rdx, %r13              # C
    mov     %rcx, %r12              # A
    
    # Broadcast alpha and beta to all 4 lanes
    vbroadcastsd %xmm0, %ymm14      # ymm14 = alpha, alpha, alpha, alpha
    vbroadcastsd %xmm1, %ymm13      # ymm13 = beta, beta, beta, beta
    
    # First, scale C's lower triangle by beta
    # Only if beta != 0 and beta != 1 (to optimize common cases)
    vxorpd  %xmm15, %xmm15, %xmm15
    vucomisd %xmm15, %xmm1
    je      .Lskip_beta_scale       # beta == 0, skip scaling
    
    # Scale lower triangle of C by beta
    xor     %r10, %r10              # i = 0
.Lscale_c_outer:
    cmp     %r15, %r10
    jge     .Lskip_beta_scale       # done scaling
    
    # Row i of C, elements 0..i
    mov     %r10, %rax
    imul    %r15, %rax              # i * n
    lea     (%r13,%rax,8), %r11     # &C[i][0]
    mov     %r10, %rbx
    inc     %rbx                    # width = i+1
    
    # Check if width >= 4 for vectorized scaling
    cmp     $4, %rbx
    jl      .Lscale_c_scalar_row
    
    # Vectorized scaling - handle 4 at a time
    xor     %r8, %r8                # j = 0
.Lscale_c_vec:
    cmp     %rbx, %r8
    jge     .Lscale_c_vec_done
    vmovupd (%r11,%r8,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r8,8)
    add     $4, %r8
    jmp     .Lscale_c_vec
.Lscale_c_vec_done:
    jmp     .Lscale_c_next_row
    
.Lscale_c_scalar_row:
    # Scalar scaling for remaining elements
    xor     %r8, %r8                # j = 0
.Lscale_c_scalar:
    cmp     %rbx, %r8
    jge     .Lscale_c_next_row
    movsd   (%r11,%r8,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    inc     %r8
    jmp     .Lscale_c_scalar
    
.Lscale_c_next_row:
    inc     %r10
    jmp     .Lscale_c_outer
    
.Lskip_beta_scale:
    # Now compute alpha * A * A^T and add to C's lower triangle
    xor     %r10, %r10              # i = 0
.Louter_i:
    cmp     %r15, %r10
    jge     .Ldone
    
    xor     %r11, %r11              # j = 0
.Linner_j:
    cmp     %r10, %r11
    jg      .Louter_i_next          # only j <= i
    
    # Compute dot product: A[i][k] * A[j][k] for k = 0..m-1
    # Calculate row pointers
    mov     %r10, %rax
    imul    %r14, %rax              # i * m
    lea     (%r12,%rax,8), %rbx     # &A[i][0]
    mov     %r11, %rax
    imul    %r14, %rax              # j * m
    lea     (%r12,%rax,8), %rbp     # &A[j][0]
    
    xor     %r8, %r8                # k = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (4 doubles)
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator
    
    # Check if m >= 4 for vectorized
    cmp     $4, %r14
    jl      .Ldot_scalar_only
    
    # Vectorized dot product: process 4 elements at a time
.Ldot_vec:
    cmp     %r14, %r8
    jge     .Ldot_vec_done
    vmovupd (%rbx,%r8,8), %ymm1
    vmovupd (%rbp,%r8,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %r8
    jmp     .Ldot_vec
    
.Ldot_vec_done:
    # Horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1    # high 128 bits to low
    vaddpd  %ymm0, %ymm1, %ymm0           # add high and low 128-bit halves
    vhaddpd %ymm0, %ymm0, %ymm0           # horizontal add
    vmovsd  %xmm0, %xmm1                  # move result to scalar
    
    # Handle remaining elements (m mod 4)
    mov     %r14, %r8
    and     $3, %r8
    jz      .Ldot_accumulate_done
    
    # Use original r8 for remainder handling
    mov     %r14, %r9
    sub     %r8, %r9                    # start index for remainder
    
.Ldot_rem:
    cmp     %r14, %r9
    jge     .Ldot_accumulate_done
    movsd   (%rbx,%r9,8), %xmm2
    mulsd   (%rbp,%r9,8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %r9
    jmp     .Ldot_rem
    
.Ldot_scalar_only:
    # Fully scalar dot product
    xor     %r9, %r9
.Ldot_scalar_loop:
    cmp     %r14, %r9
    jge     .Ldot_accumulate_done
    movsd   (%rbx,%r9,8), %xmm2
    mulsd   (%rbp,%r9,8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %r9
    jmp     .Ldot_scalar_loop
    
.Ldot_accumulate_done:
    # dot product is now in xmm1
    # result = alpha * dot + C[i][j]
    vmulsd  %xmm14, %xmm1, %xmm2    # alpha * dot
    mov     %r10, %rax
    imul    %r15, %rax              # i * n
    add     %r11, %rax              # + j
    lea     (%r13,%rax,8), %rdx     # &C[i][j]
    movsd   (%rdx), %xmm3           # C[i][j]
    addsd   %xmm2, %xmm3            # alpha*dot + C[i][j]
    movsd   %xmm3, (%rdx)           # store back
    
    inc     %r11
    jmp     .Linner_j
    
.Louter_i_next:
    inc     %r10
    jmp     .Louter_i
    
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size syrk, .-syrk
