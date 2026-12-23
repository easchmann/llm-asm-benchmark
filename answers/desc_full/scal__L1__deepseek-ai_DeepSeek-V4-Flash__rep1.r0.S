.text
.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    # We need to use rdx/rcx/rax for our own purposes after saving arguments.
    xorl %eax, %eax          # i = 0 (index pointer offset)
    
.Lloop:
    cmpq %rdi, %rax          # if i >= n, exit
    jae .Ldone
    
    # Process 4 doubles at a time if possible
    leaq 4(%rax), %rcx       # i+4
    cmpq %rdi, %rcx
    ja .Lscalar              # less than 4 remaining -> scalar
    
    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a, a, a, a}
    vmovupd (%rsi,%rax,8), %ymm2   # load 4 doubles from x[i]
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)   # store back
    addq $4, %rax
    jmp .Lloop
    
.Lscalar:
    # Process 1-3 remaining elements
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rax,8)
    incq %rax
    jmp .Lloop
    
.Ldone:
    vzeroupper              # clear upper AVX state
    ret
