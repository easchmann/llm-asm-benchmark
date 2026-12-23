.text
.globl scal

scal:
    # rdi = n (number of doubles)
    # xmm0 = a (scalar double)
    # rdx = x (pointer to double array)
    
    test %rdi, %rdi
    jz .Ldone
    
    # Broadcast scalar a to all 4 positions in ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Process 4 doubles at a time
    cmp $4, %rdi
    jl .Lscalar_loop
    
.Lvector_loop:
    # Load 4 doubles, multiply, store
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lvector_loop
    
.Lscalar_loop:
    # Process remaining 1-3 elements
    test %rdi, %rdi
    jz .Ldone
    
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx)
    
    add $8, %rdx
    dec %rdi
    jmp .Lscalar_loop
    
.Ldone:
    ret
