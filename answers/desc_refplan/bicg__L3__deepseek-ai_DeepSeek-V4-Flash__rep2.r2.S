.text
.globl bicg
# bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r10          # r10 = m
    movq    %rsi, %r11          # r11 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = s
    movq    %r8,  %r14          # r14 = q
    movq    %r9,  %r15          # r15 = p
    movq    8(%rsp), %rax       # rax = r
    movq    %rax, %rbx          # rbx = r
    
    # Clean s: set all m entries to 0
    movq    %r10, %rax          # rax = m
    shrq    $2, %rax
    shlq    $2, %rax            # rax = m & -4 (vector boundary)
    movq    %rax, %rcx          # rcx = vector boundary
    
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax          # j = 0
    
.Ls_vec:
    cmpq    %rcx, %rax
    jge     .Ls_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls_vec
    
.Ls_scalar:
    cmpq    %r10, %rax
    jge     .Ls_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Ls_scalar

.Ls_done:
    # Main loop over rows
    xorl    %eax, %eax          # i = 0
    movq    %r12, %rdx          # row_ptr = A (rdx)
    
    # Precompute m*8 for row advancement
    leaq    (,%r10,8), %r8      # r8 = m*8
    
.Lrow_loop:
    cmpq    %r11, %rax
    jge     .Lfinished
    
    # Broadcast r[i] into ymm3
    movsd   (%rbx,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm3
    
    # Clear accumulator for q
    vxorps  %ymm2, %ymm2, %ymm2
    
    # Vector dot product part
    movq    %r10, %rcx
    andq    $-4, %rcx           # rcx = m & -4
    xorl    %esi, %esi          # j = 0
    
.Lvec:
    cmpq    %rcx, %rsi
    jge     .Lscalar
    
    vmovupd (%rdx,%rsi,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r15,%rsi,8), %ymm5    # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm6     # A*p
    vaddpd  %ymm6, %ymm2, %ymm2     # accumulate q
    
    vmulpd  %ymm3, %ymm4, %ymm6     # A*r[i]
    vmovupd (%r13,%rsi,8), %ymm7     # s[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rsi,8)
    
    addq    $4, %rsi
    jmp     .Lvec
    
.Lscalar:
    cmpq    %r10, %rsi
    jge     .Lrow_done
    
    # Scalar part for tail
    movsd   (%rdx,%rsi,8), %xmm4     # A[i][j]
    movsd   (%r15,%rsi,8), %xmm5     # p[j]
    mulsd   %xmm5, %xmm4             # A*p
    addsd   %xmm4, %xmm2             # accumulate q (low 64 bits)
    
    movsd   (%rdx,%rsi,8), %xmm4     # reload A[i][j]
    mulsd   %xmm3, %xmm4             # A*r[i]
    movsd   (%r13,%rsi,8), %xmm5     # s[j]
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r13,%rsi,8)
    
    incq    %rsi
    jmp     .Lscalar
    
.Lrow_done:
    # Reduce ymm2 to scalar q[i]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)     # store q[i]
    
    # Advance pointers
    addq    %r8, %rdx               # row_ptr += m*8
    incq    %rax                    # i++
    jmp     .Lrow_loop
    
.Lfinished:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
