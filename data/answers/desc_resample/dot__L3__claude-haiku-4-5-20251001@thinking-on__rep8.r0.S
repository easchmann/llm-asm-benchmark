.text
.globl dot
.type dot, @function
dot:
    test rdi, rdi
    jle .Lzero
    
    xorpd xmm0, xmm0
    
    mov rdi, rax
    shr $1, rax
    
    test rax, rax
    jz .Lhandle_single
    
.Lloop_pairs:
    movupd (rsi), xmm2
    movupd (rdx), xmm3
    mulpd xmm2, xmm3
    addpd xmm3, xmm0
    
    add $16, rsi
    add $16, rdx
    dec rax
    jnz .Lloop_pairs
    
.Lhandle_single:
    test $1, rdi
    jz .Lsum_accumulator
    
    movsd (rsi), xmm2
    movsd (rdx), xmm3
    mulsd xmm2, xmm3
    addsd xmm3, xmm0
    
.Lsum_accumulator:
    movapd xmm0, xmm1
    shufpd $1, xmm1, xmm1
    addpd xmm1, xmm0
    ret
    
.Lzero:
    xorpd xmm0, xmm0
    ret
