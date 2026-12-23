.globl dot
.text

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    xor     %eax, %eax            # Used as zero for vxorpd
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator for sum
    vxorpd  %xmm1, %xmm1, %xmm1   # accumulator for sum (second lane for AVX)
    
    # We'll process 8 doubles per iteration using AVX2
    mov     %rdi, %rcx            # copy n to rcx
    shr     $3, %rcx              # rcx = n / 8 (number of 8-double groups)
    je      .Lhandle_tail         # if n < 8, skip loop
    
    .align 16
.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lloop8
    
    # Horizontal add of ymm0: two 256-bit halves
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vzeroupper
    
    # Now handle tail: at most 7 elements left
.Lhandle_tail:
    mov     %rdi, %rcx
    and     $7, %rcx              # rcx = n % 8
    je      .Ldone                # if no tail, done
    
    # Scalar loop for tail
    xor     %eax, %eax            # index i = 0
.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rcx, %rax
    jne     .Ltail_loop
    
.Ldone:
    # At this point xmm0 contains the result (either after horizontal add or scalar adds)
    ret

.size dot, .-dot
