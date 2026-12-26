.globl dot
.text

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    xor     %eax, %eax            # zero register for vxorpd
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator 1
    vxorpd  %xmm1, %xmm1, %xmm1   # accumulator 2
    
    # Process 8 doubles per iteration
    mov     %rdi, %rcx            # rcx = n
    shr     $3, %rcx              # rcx = n / 8
    je      .Lhandle_tail         # if n < 8, skip loop
    
    .align 16
.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   # add to accumulator 1
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lloop8
    
    # Horizontal add: extract upper 128 bits, add to lower
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = sum of all 8 elements
    vzeroupper
    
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
    ret

.size dot, .-dot
