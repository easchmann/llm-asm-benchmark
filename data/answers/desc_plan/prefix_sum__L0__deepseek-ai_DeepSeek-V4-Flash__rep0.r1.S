.globl prefix_sum
.text

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    
    testq %rdi, %rdi
    jz .Ldone
    
    # ---- Vector loop: process floor(n/4)*4 elements ----
    movq %rdi, %rcx
    andq $-4, %rcx            # rcx = vec_count (multiple of 4)
    jz .Lscalar_only
    
    # End pointer for vector loop
    leaq (%rsi,%rcx,8), %r8
    
    # Vector accumulator = 0
    vpxor %ymm0, %ymm0, %ymm0
    
.Lvector_loop:
    vmovdqu (%rsi), %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    cmpq %r8, %rsi
    jb .Lvector_loop
    
    # Extract last lane (lane 3) of ymm0 into rax
    vpermq $0x1b, %ymm0, %ymm0   # [lane3, lane2, lane1, lane0]
    vmovq %xmm0, %rax             # get lane 3 (now in lane 0)
    jmp .Lscalar_loop_start
    
.Lscalar_only:
    xorl %eax, %eax              # rax = 0 (initial sum)
    
.Lscalar_loop_start:
    # rcx still has vec_count (or 0 if scalar_only)
    # r9 = rem = n - vec_count
    movq %rdi, %r9
    subq %rcx, %r9
    
    # If rem == 0, done
    testq %r9, %r9
    jz .Ldone
    
.Lscalar_loop:
    addq (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
