    .globl syrk
    .text

syrk:
    # Args: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = m
    movq    %rdx, %r12          # r12 = C
    movq    %rcx, %r13          # r13 = A

    # rbx = m & ~3
    movq    %r15, %rbx
    andq    $-4, %rbx

    # i = 0
    xorl    %edi, %edi

.Louter:
    cmpl    %r14d, %edi
    jge     .Ldone

    # Compute ptr_C_i = r12 + edi * n * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (, %rax, 8), %rax
    addq    %r12, %rax          # rax = C + i*n*8  (row i of C)
    movq    %rax, %r8           # r8 = ptr_C_i

    # Compute ptr_A_i = r13 + edi * m * 8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (, %rax, 8), %rax
    addq    %r13, %rax          # rax = A + i*m*8  (row i of A)
    movq    %rax, %r9           # r9 = ptr_A_i

    # j = 0
    xorl    %ecx, %ecx

.Ljloop:
    cmpl    %edi, %ecx
    jg      .Lnext_i

    # ptr_A_j = r13 + ecx * m * 8
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (, %rax, 8), %rax
    addq    %r13, %rax          # rax = A + j*m*8  (row j of A)
    movq    %rax, %r10          # r10 = ptr_A_j

    # Dot product of r9 (row i) and r10 (row j), length m
    vpxorq  %ymm2, %ymm2, %ymm2

    # Vector part: k from 0 to (m&~3)-1
    movq    %rbx, %rdx          # rdx = m & ~3
    leaq    (%r9), %rsi         # rsi = ptr to row i current
    leaq    (%r10), %rdi        # rdi = ptr to row j current

    testq   %rdx, %rdx
    je      .Lscalar_tail

.Lvec_loop:
    vmovuppd (%rsi), %ymm3
    vmovuppd (%rdi), %ymm4
    vmulpd   %ymm3, %ymm4, %ymm3
    vaddpd   %ymm3, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    jne     .Lvec_loop

.Lscalar_tail:
    # Reduce ymm2 to scalar
    vmovapd  %ymm2, %xmm3
    vmovhlpd %xmm3, %xmm2
    vaddpd   %xmm2, %xmm3, %xmm3

    # Now xmm3 has lane0+lane1, and ymm2 has lane2+lane3 in xmm2... 
    # Wait, let me do this properly:
    # ymm2 = [a0, a1, a2, a3]
    # I want a0+a1+a2+a3
    # vmovapd ymm2, xmm3  -> xmm3 = [a0, a1]
    # vmovhlpd xmm3, xmm2 -> xmm2 = [a1, a1]? No, vmovhlpd moves high to low.
    # Let me use:
    # vmovapd ymm2, xmm3   # xmm3 = [a0, a1]
    # vpermilpd or just:
    # Actually simpler:
    # vmovupd (%rsp), ... no.
    
    # Better: 
    # vmovapd ymm2, xmm3    # xmm3 = [a0, a1]
    # vmovhlpd xmm3, xmm2   # xmm2 = [a1, a1]  -- this is wrong
    
    # Let me use:
    # The four elements are a0,a1,a2,a3 in ymm2
    # I can do:
    # vmovapd ymm2, xmm3     # xmm3 = [a0, a1]
    # vextractf128 $1, ymm2, xmm2  # xmm2 = [a2, a3]  (if AVX2)
    # vaddpd xmm3, xmm2, xmm3     # xmm3 = [a0+a2, a1+a3]
    # vaddsd xmm3, xmm3, xmm3     # wait, that's not right for pairwise
    
    # Simpler approach for 4 doubles:
    # vmovapd ymm2, xmm3      # xmm3 = [a0, a1]
    # vpermilpd $5, ymm2, xmm2  # xmm2 = [a3, a2]  -- reversed? vpermilpd with 0b01010101 = 0x55
    # Actually, let me just do it step by step with vextractf128:
    
    vextractf128 $0, %ymm2, %xmm3   # xmm3 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm2   # xmm2 = [a2, a3]
    vaddpd   %xmm3, %xmm2, %xmm3    # xmm3 = [a0+a2, a1+a3]
    vaddsd   %xmm3, %xmm3, %xmm3    # wait, vaddsd adds low doubles: (a0+a2) + (a1+a3)? No!
    # vaddsd adds the low double of each: low of xmm3 is a0+a2, and we need to add a1+a3.
    # I need: (a0+a2) + (a1+a3)
    # vaddpd gives [a0+a2, a1+a3] in xmm3
    # Now I need to sum the two elements of xmm3.
    # vaddsd xmm3, xmm3, xmm3 would give low = low+low = (a0+a2)+(a0+a2). Wrong.
    # I need to shuffle: 
    vshufpd  $5, %xmm3, %xmm2      # xmm2 = [a1+a3, a1+a3] (shuffle: 0101 means element 1 goes to both)
    vaddpd   %xmm3, %xmm2, %xmm3   # xmm3 = [a0+a2+a1+a3, ...]
    # Now xmm3 low = sum of all four

    # xmm3 now holds the dot product (low element)
    # For scalar tail, we add more: but we should keep the full value
    # Actually, let me keep it in xmm3 as a scalar (just use the low element)
    # For the scalar tail, we add scalar products to xmm3

    # Scalar tail: k from m&~3 to m-1
    # rsi and rdi already point past the vector part
    movq    %r15, %rdx
    subq    %rbx, %rdx          # rdx = m - (m&~3) = number of scalar elements
    
    # rsi = ptr to row i at position (m&~3), rdi = ptr to row j at position (m&~3)
    
.Lscalar_loop:
    testq   %rdx, %rdx
    je      .Lapply
    vmulsd   (%rsi), %xmm3, %xmm4
    vaddsd   (%rdi), %xmm4, %xmm3
    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %rdx
    jmp     .Lscalar_loop

.Lapply:
    # xmm3 = dot product
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r8 + j*8 = r8 + rcx*8
    
    leaq    (%r8, %rcx, 8), %rax   # rax = C[i][j]
    vmulsd   (%rax), %xmm1, %xmm4   # xmm4 = beta * C[i][j]
    vmulsd   %xmm3, %xmm0, %xmm5    # wait, can't use xmm5 like that. vmulsd with three operands? 
    # No, VMULSD is binary. Let me do:
    # xmm4 = beta * C[i][j]
    # xmm5 = alpha * dot
    # C[i][j] = xmm4 + xmm5
    
    vmulsd   (%rax), %xmm1, %xmm4   # xmm4 = beta * C[i][j]
    vmovsd   %xmm3, %xmm5
    vmulsd   %xmm0, %xmm5, %xmm5    # xmm5 = alpha * dot
    vaddsd   %xmm4, %xmm5, %xmm5    # xmm5 = beta*C[i][j] + alpha*dot
    vmovsd   %xmm5, (%rax)          # C[i][j] = result

    # j++
    addl    $1, %ecx
    jmp     .Ljloop

.Lnext_i:
    addl    $1, %edi
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
