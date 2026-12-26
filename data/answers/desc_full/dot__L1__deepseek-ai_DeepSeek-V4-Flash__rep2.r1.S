    .text
    .globl dot
    .type dot, @function

dot:
    xorps   %xmm0, %xmm0          # sum = 0.0
    
    # Handle large n with AVX2 (4 doubles per vector)
    mov     %rdi, %rax            # n
    shr     $2, %rax              # n / 4
    jz      .Lscalar_loop         # if n < 4, skip
        
    vxorpd  %ymm1, %ymm1, %ymm1   # vector sum = 0 (4 lanes)
    
.Lvector_loop:
    vmovupd (%rsi), %ymm2         # load 4 x[i]
    vmovupd (%rdx), %ymm3         # load 4 y[i]
    vfmadd231pd %ymm3, %ymm2, %ymm1  # sum += x[i]*y[i]
    
    add     $32, %rsi             # advance pointer by 32 bytes (4 doubles)
    add     $32, %rdx
    dec     %rax
    jnz     .Lvector_loop
    
    # Reduce vector sum to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1   # lower + upper half
    vhaddpd %xmm1, %xmm1, %xmm1   # horizontal add (2+2)
    vmovsd  %xmm1, %xmm0          # put in result
    
    # Handle remainder (n % 4)
    mov     %rdi, %rax
    and     $3, %rax              # n % 4
    jz      .Ldone
    
.Lscalar_loop:
    movsd   (%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lscalar_loop
    
.Ldone:
    ret
    .size dot, .-dot
