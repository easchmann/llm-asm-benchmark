# void scal(long n, double a, double *x)
# System V x86-64 calling convention:
#   rdi = n
#   rsi = x
#   xmm0 = a

    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    
    # Check if n == 0
    test    rdi, rdi
    je      .Lreturn
    
    # rax = n
    mov     rax, rdi
    
    # Compute end of vector part: n & -4
    mov     rcx, rax
    and     rcx, -4           # rcx = (n/4)*4
    
    # rdx = i (element index for loop)
    xor     rdx, rdx
    
    # Broadcast a to ymm0
    vbroadcastsd  ymm0, xmm0
    
    # Vector loop: process 4 elements at a time
.Lvec_loop:
    cmp     rdx, rcx
    jge     .Lvec_done
    
    # r8 = &x[rdx]
    lea     r8, [rsi + rdx*8]
    
    # Load, multiply, store
    vmovupd ymm1, (r8)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd (r8), ymm1
    
    add     rdx, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail: process remaining elements from rdx to n-1
    cmp     rdx, rax
    jge     .Lzeroupr
    
.Lscalar_loop:
    lea     r8, [rsi + rdx*8]
    vmovsd  xmm1, (r8)
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  (r8), xmm1
    add     rdx, 1
    cmp     rdx, rax
    jl      .Lscalar_loop

.Lzeroupr:
    vzeroupper
    ret

.Lreturn:
    vzeroupper
    ret

    .size scal, .-scal
