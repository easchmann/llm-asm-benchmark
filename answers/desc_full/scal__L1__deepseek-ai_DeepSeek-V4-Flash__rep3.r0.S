.globl scal
.text

scal:
    # Function signature: void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x
    
    # Broadcast scalar 'a' into an AVX register (YMM)
    vbroadcastsd %xmm0, %ymm0
    
    # Determine if n < 4 (scalar tail)
    cmp $4, %rdi
    jl  .Lscalar_tail
    
    # Vector loop processes 4 doubles at a time using AVX2
    xor %rcx, %rcx                # i = 0
    mov %rdi, %r8
    and $-4, %r8                  # vector_count = n & ~3
    
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)   # store back
    add $4, %rcx
    cmp %r8, %rcx
    jl  .Lvector_loop
    
    # Handle remaining elements
    mov %r8, %rcx
    cmp %rdi, %rcx
    jge .Ldone

.Lscalar_tail:
    # Process remaining elements one at a time (0 to 3 elements)
    movsd %xmm0, %xmm1             # keep scalar a in xmm1
.Lscalar_loop:
    mulsd (%rsi,%rcx,8), %xmm1     # load, multiply by a
    movsd %xmm1, (%rsi,%rcx,8)     # store back
    inc %rcx
    cmp %rdi, %rcx
    jl  .Lscalar_loop

.Ldone:
    vzeroupper                     # clear upper bits of YMM registers
    ret
