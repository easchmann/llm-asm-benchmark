    .file   "scal.S"
    .text
    .globl  scal
    .type   scal, @function
scal:
    # System V: rdi=n, rsi=x (pointer), xmm0=a
    # Save n
    movq    %rdi, %r10          # r10 = n
    
    # Compute number of elements in the vector part: n & ~3
    movq    %rdi, %r11
    andq    $-4, %r11           # r11 = n & ~3 (element count for vector part)
    
    # Broadcast a to all 4 lanes of ymm0
    vpbroadcastq %ymm0, %xmm0
    
    # Compute number of 256-bit vector iterations
    shrq    $2, %r11            # r11 = (n & ~3) / 4
    
    # Vector loop
    testq   %r11, %r11
    je      .Lscalar_start
    
.Lvector_loop:
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %r11
    jne     .Lvector_loop

.Lscalar_start:
    # rsi now points to x + (n & ~3) * 8
    # Remaining elements: n & 3
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Ldone
    
.Lscalar_loop:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
