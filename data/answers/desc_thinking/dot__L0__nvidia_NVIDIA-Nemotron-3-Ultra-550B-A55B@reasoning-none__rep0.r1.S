.text
.globl dot
.type dot, @function
dot:
    # Input: rdi = n (long), rsi = x (double*), rdx = y (double*)
    # Output: xmm0 = result (double)
    
    testq   %rdi, %rdi
    jle     .Lreturn_zero
    
    vxorpd  %xmm0, %xmm0, %xmm0          # sum_vec = 0
    vxorpd  %xmm1, %xmm1, %xmm1          # sum_vec2 = 0
    vxorpd  %xmm2, %xmm2, %xmm2          # sum_vec3 = 0
    vxorpd  %xmm3, %xmm3, %xmm3          # sum_vec4 = 0
    
    movq    %rdi, %rcx
    shrq    $4, %rcx                      # rcx = n / 4
    testq   %rcx, %rcx
    je      .Ltail
    
.Lvector_loop:
    vmovupd (%rsi), %xmm4                 # load x[i..i+3]
    vmovupd (%rdx), %xmm5                 # load y[i..i+3]
    vmulpd  %xmm5, %xmm4, %xmm4           # x * y
    vaddpd  %xmm4, %xmm0, %xmm0           # sum_vec += x*y
    
    vmovupd 32(%rsi), %xmm4               # load x[i+4..i+7]
    vmovupd 32(%rdx), %xmm5               # load y[i+4..i+7]
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1           # sum_vec2 += x*y
    
    vmovupd 64(%rsi), %xmm4               # load x[i+8..i+11]
    vmovupd 64(%rdx), %xmm5               # load y[i+8..i+11]
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2           # sum_vec3 += x*y
    
    vmovupd 96(%rsi), %xmm4               # load x[i+12..i+15]
    vmovupd 96(%rdx), %xmm5               # load y[i+12..i+15]
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3           # sum_vec4 += x*y
    
    addq    $128, %rsi                    # advance x by 16 elements (128 bytes)
    addq    $128, %rdx                    # advance y by 16 elements
    decq    %rcx
    jne     .Lvector_loop
    
    # Horizontal reduction of 4 accumulators
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    
    # Reduce xmm0 to scalar
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
.Ltail:
    # Handle remaining elements (n % 16)
    andq    $15, %rdi
    je      .Lreturn
    
    # Process remainder in chunks of 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lremainder_scalar
    
.Lremainder_vector:
    vmovupd (%rsi), %xmm4
    vmovupd (%rdx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lremainder_vector
    
    # Final reduction
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
.Lremainder_scalar:
    andq    $3, %rdi
    je      .Lreturn
    
.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop
    
.Lreturn:
    ret
    
.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
.size dot, .-dot
