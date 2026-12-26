.globl scal
scal:
    vbroadcastsd %xmm0, %ymm0        # ymm0 = [a,a,a,a]
    
    movq %rdi, %rax
    andq $-4, %rax                  # rax = n rounded down to multiple of 4
    
    xorq %rcx, %rcx                 # i = 0
    
    # Vector loop (4 doubles at a time)
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop
    
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1      # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)    # store back
    
    addq $4, %rcx
    jmp .Lvector_loop
    
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone
    
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1  # x[i] * a
    vmovsd %xmm1, (%rsi,%rcx,8)
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
