# x86-64 assembly implementation of spark_flattening
# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

.globl spark_flattening
.text
spark_flattening:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    test rdi, rdi
    jle .Lend
    
    xor r8, r8              # i = 0
    
.Louter:
    cmp r8, rdi
    jge .Lend
    
    # Initialize m = 1.0
    movsd .Lone(%rip), %xmm0
    
    # Inner loop: ii from i-1 to i+1
    mov r9, r8
    sub r9, 1               # ii = i - 1
    
.Linner:
    cmp r9, r8
    jg .Linner_end          # if ii > i + 1, break
    
    # Calculate indices and load values
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    lea rax, [r9 + 4]       # ii + 3
    mov rcx, rax
    imul rcx, 7
    add rcx, 4              # offset for PRES
    movsd (rsi, rcx, 8), %xmm1
    
    lea rax, [r9 + 2]       # ii + 1
    mov rcx, rax
    imul rcx, 7
    add rcx, 4
    movsd (rsi, rcx, 8), %xmm2
    
    subsd %xmm2, %xmm1      # dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    lea rax, [r9 + 5]       # ii + 4
    mov rcx, rax
    imul rcx, 7
    add rcx, 4
    movsd (rsi, rcx, 8), %xmm3
    
    lea rax, [r9 + 1]       # ii
    mov rcx, rax
    imul rcx, 7
    add rcx, 4
    movsd (rsi, rcx, 8), %xmm2
    
    subsd %xmm2, %xmm3      # dp2
    
    # ad = |dp|, ad2 = |dp2|
    movapd %xmm1, %xmm5
    andpd .Lmask_abs(%rip), %xmm5
    
    movapd %xmm3, %xmm6
    andpd .Lmask_abs(%rip), %xmm6
    
    # beta = ad / max(ad2, 1e-99)
    movsd .Leps(%rip), %xmm7
    maxsd %xmm6, %xmm7
    movapd %xmm5, %xmm8
    divsd %xmm7, %xmm8
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    lea rax, [r9 + 3]       # ii + 3
    mov rcx, rax
    imul rcx, 7
    add rcx, 5              # GAMC
    movsd (rsi, rcx, 8), %xmm9
    
    lea rax, [r9 + 3]
    mov rcx, rax
    imul rcx, 7
    add rcx, 4              # PRES
    movsd (rsi, rcx, 8), %xmm10
    
    mulsd %xmm10, %xmm9
    movapd %xmm5, %xmm11
    divsd %xmm9, %xmm11
    
    # f = clamp((0.85 - beta) / 0.1, 0, 1)
    movsd .L085(%rip), %xmm2
    subsd %xmm8, %xmm2
    movsd .L01(%rip), %xmm3
    divsd %xmm3, %xmm2
    minsd .Lone(%rip), %xmm2
    maxsd .Lzero(%rip), %xmm2
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    lea rax, [r9 + 4]
    mov rcx, rax
    imul rcx, 7
    add rcx, 1              # VELX
    movsd (rsi, rcx, 8), %xmm3
    
    lea rax, [r9 + 2]
    mov rcx, rax
    imul rcx, 7
    add rcx, 1
    movsd (rsi, rcx, 8), %xmm4
    
    ucomisd %xmm4, %xmm3
    jb .Lthen                # if xmm3 < xmm4
    
    # else: f = 1.0
    movsd .Lone(%rip), %xmm2
    jmp .Lafter_if
    
.Lthen:
    # fz = clamp((0.75 - z) / 0.5, 0, 1)
    movsd .L075(%rip), %xmm5
    subsd %xmm11, %xmm5
    movsd .L05(%rip), %xmm6
    divsd %xmm6, %xmm5
    minsd .Lone(%rip), %xmm5
    maxsd .Lzero(%rip), %xmm5
    
    # f = max(f, fz)
    maxsd %xmm5, %xmm2
    
.Lafter_if:
    # m = min(m, f)
    minsd %xmm2, %xmm0
    
    # Next iteration
    inc r9
    cmp r9, r8
    jle .Linner
    
.Linner_end:
    # Store result
    movsd %xmm0, (rdx, r8, 8)
    
    inc r8
    jmp .Louter
    
.Lend:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Leps:      .double 1e-99
.L085:      .double 0.85
.L075:      .double 0.75
.L01:       .double 0.1
.L05:       .double 0.5
.Lmask_abs: .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
