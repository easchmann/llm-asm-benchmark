    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push    %rbp
    mov     %rsp, %rbp
    sub     $64, %rsp
    
    # Save callee-saved registers
    mov     %rbx, -8(%rbp)
    mov     %r12, -16(%rbp)
    mov     %r13, -24(%rbp)
    
    mov     %rdi, %r12           # n
    mov     %rsi, %r13           # q
    mov     %rdx, %rbx           # shock
    
    # tiny is in xmm0 (already in a scalar XMM register)
    movsd   %xmm0, -32(%rbp)     # save tiny to stack
    
    # Allocate space for c array (n+2 doubles)
    lea     2(%r12), %rax
    shl     $3, %rax              # (n+2)*8 bytes
    sub     %rax, %rsp
    mov     %rsp, %r14            # c array pointer
    
    # Loop 1: compute c[j] for j = -1 to n
    xor     %rcx, %rcx            # j index from 0 to n+1 (represents cells -1 to n)
    
.Lcompute_c:
    cmp     %r12, %rcx
    jg      .Lcompute_c_done      # if j > n, done
    
    # Get cell index in q: q[7*(j+1)+offset]
    lea     1(%rcx), %rax         # j+1
    imul    $56, %rax, %rax       # 7*8*(j+1)
    add     %r13, %rax            # q + offset
    
    # Load gamma[j], p[j], rho[j]
    movsd   40(%rax), %xmm1       # gamma (offset 5*8)
    movsd   32(%rax), %xmm2       # pressure (offset 4*8)
    movsd   0(%rax), %xmm3        # density (offset 0*8)
    
    # gamma * p
    mulsd   %xmm2, %xmm1          # gamma*p
    
    # max(rho, tiny)
    movsd   -32(%rbp), %xmm4      # tiny
    maxsd   %xmm3, %xmm4          # max(rho, tiny)
    
    # gamma*p / max(rho, tiny)
    divsd   %xmm4, %xmm1
    
    # sqrt
    sqrtsd  %xmm1, %xmm1
    
    # Store to c[rcx]
    movsd   %xmm1, (%r14,%rcx,8)
    
    inc     %rcx
    jmp     .Lcompute_c
    
.Lcompute_c_done:

    # Loop 2: process each cell i = 0 to n-1
    xor     %rcx, %rcx            # i = 0
    
.Lprocess_i:
    cmp     %r12, %rcx
    jge     .Ldone
    
    # Load necessary values for cell i-1, i, i+1
    # q offset calculation: (i+1)*56 + base
    lea     1(%rcx), %rax         # i+1
    imul    $56, %rax, %rax
    add     %r13, %rax            # q + 56*(i+1)
    
    # For p[i-1]: cell i-1 is q[7*i+...], so offset = (i)*56
    mov     %rcx, %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   32(%rdx), %xmm0       # p[i-1]
    
    # For p[i]: current cell pointer in rax
    movsd   32(%rax), %xmm1       # p[i]
    
    # For p[i+1]: cell i+1 -> offset = (i+2)*56
    lea     2(%rcx), %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   32(%rdx), %xmm2       # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    minsd   %xmm1, %xmm0
    minsd   %xmm2, %xmm0          # xmm0 = pmin
    
    # For c[i-1], c[i], c[i+1]
    movsd   (%r14,%rcx,8), %xmm1  # c[i]
    lea     -1(%rcx), %rdx
    movsd   (%r14,%rdx,8), %xmm2  # c[i-1]
    lea     1(%rcx), %rdx
    movsd   (%r14,%rdx,8), %xmm3  # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1          # xmm1 = cmin
    
    # div = 0.5*(u[i+1] - u[i-1])
    # u is at offset 8 bytes (1 double) from cell start
    lea     -1(%rcx), %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   8(%rdx), %xmm2        # u[i-1]
    
    lea     2(%rcx), %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   8(%rdx), %xmm3        # u[i+1]
    
    subsd   %xmm2, %xmm3          # u[i+1] - u[i-1]
    mulsd   .Lhalf(%rip), %xmm3   # 0.5*...
    movsd   %xmm3, -40(%rbp)      # save div
    
    # grad = |0.5*(p[i+1] - p[i-1])|
    movsd   32(%rdx), %xmm4       # p[i+1] (same rdx as above)
    movsd   -8(%rdx), %xmm5       # p[i-1] (careful: -8 offset from rdx? No, need recompute)
    # actually reload p[i-1]
    mov     %rcx, %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   32(%rdx), %xmm5       # p[i-1]
    lea     2(%rcx), %rdx
    imul    $56, %rdx, %rdx
    add     %r13, %rdx
    movsd   32(%rdx), %xmm4       # p[i+1]
    
    subsd   %xmm5, %xmm4          # p[i+1] - p[i-1]
    mulsd   .Lhalf(%rip), %xmm4   # 0.5*...
    andpd   .Labsmask(%rip), %xmm4 # |...|
    
    # Check grad >= 0.5*pmin
    mulsd   .Lhalf(%rip), %xmm0   # 0.5*pmin
    comisd  %xmm0, %xmm4          # grad vs 0.5*pmin
    jb      .Lset_zero            # grad < 0.5*pmin -> shock=0
    
    # Check -(0.1*cmin) >= div
    mulsd   .Lpoint1(%rip), %xmm1  # 0.1*cmin
    xorpd   %xmm5, %xmm5
    subsd   %xmm1, %xmm5          # -(0.1*cmin)
    movsd   -40(%rbp), %xmm3      # div
    comisd  %xmm3, %xmm5          # -(0.1*cmin) >= div?
    jb      .Lset_zero
        
    # Both conditions true -> shock=1
    movq    $1, (%rbx,%rcx,8)
    jmp     .Lnext_i
    
.Lset_zero:
    movq    $0, (%rbx,%rcx,8)
    
.Lnext_i:
    inc     %rcx
    jmp     .Lprocess_i
    
.Ldone:
    # Restore stack
    mov     %rbp, %rsp
    pop     %rbp
    ret

.section .rodata
.align 8
.Lhalf:    .double 0.5
.Lpoint1:  .double 0.1
.Labsmask: .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.size spark_shockdetect, .-spark_shockdetect
