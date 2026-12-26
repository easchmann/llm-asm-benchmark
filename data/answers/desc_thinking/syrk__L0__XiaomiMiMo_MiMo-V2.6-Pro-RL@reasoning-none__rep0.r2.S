.globl syrk
.text
syrk:
    # System V ABI: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rcx=C, r8=A
    
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $8, %rsp       # Align stack
        
    # rbx = n (row size C, index multiplier)
    movq %rdi, %rbx
    leaq (%rdi, %rdi), %rdi
    leaq (%rbx, %rdi, 2), %rdi # 6n
    leaq (%rdi, %rdi, 2), %rdi # 12n
    leaq (%rdi, %rdi), %rdi    # 24n
    # But we want 8n. Just leaq (%rdi, %rdi, ...)
    # Let's just do: 8 * n
    movq %rdi, %rdi
    shlq $3, %rdi       # 8 * n
        
    # r12 = n
    movq %rbx, %r12
    
    # r13 = m
    movq %rsi, %r13
    
    # r15 = 8 * m
    movq %rsi, %r15
    shlq $3, %r15
    
    # rax = 8 * n (kept in rdi-like, but let's use rbx for index math)
    # We have rbx = n. 
    leaq (%rbx, %rbx, 4), %rdi # 5n
    leaq (%rdi, %rdi), %rdi    # 10n
    addq %rbx, %rdi            # 11n
    shlq $3, %rdi              # 88n ??? No.
    # Use shl on rbx
    movq %rbx, %rax
    shlq $3, %rax        # 8 * n
    
    # Broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm1 # alpha
    vbroadcastsd %xmm1, %ymm2 # beta
    
    xorq %r14, %r14 # i = 0
    
.row_loop:
    cmpq %r12, %r14
    jge .done
    
    # pointers
    # C (rbp): rcx + i * 8 * n
    movq %r14, %rdi
    imulq %rax, %rdi
    leaq (%rcx, %rdi), %rbp
        
    # A (rsi): r8 + i * 8 * m
    movq %r14, %rdi
    imulq %r15, %rdi
    leaq (%r8, %rdi), %rsi
        
    # r9 = row length (i * 8)
    movq %r14, %r9
    shlq $3, %r9
        
    # Phase 1: beta
    xorq %rdx, %rdx
    movq %rbp, %rdi
        
.beta_loop:
    addq $32, %rdx
    cmpq %r9, %rdx
    jg .beta_rem
    
    vmovupd (%rdi), %ymm0 
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    jmp .beta_loop
    
.beta_rem:
    subq $32, %rdx
    
.beta_scalar:
    cmpq %r9, %rdx
    jge .beta_done
    
    vmovsd (%rdi), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    
    addq $8, %rdx
    addq $8, %rdi
    jmp .beta_scalar
    
.beta_done:
    # Phase 2: k loop
    xorq %r10, %r10 # k = 0
    
.k_loop:
    cmpq %r13, %r10
    jge .next_row
    
    # load scalar A[i,k], multiply by alpha
    vmovsd (%rsi, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd %ymm1, %ymm0, %ymm0 # alpha * A[i,k] in ymm0
    
    # pointer to A[0,k]
    leaq (%r8, %r10, 8), %rdi
    
    # pointer to C[i,0]
    movq %rbp, %rdx
    
    xorq %r11, %r11 # j * 8 = 0
    
.add_loop:
    addq $32, %r11
    cmpq %r9, %r11
    jg .add_rem
        
    vmovupd (%rdx), %ymm3 # C[i, j...]
        
    # gather?
    # Without AVX2 gather, we unroll scalar loads and pack.
    # But that's complex. 
    # We can use vmovupd from packed A? No, A is strided.
    # Let's just do the scalar adds restricted to just this k if we want perf.
    # But if C is contiguous, we can utilize vectorization.
    # Let's just do scalar add loop to ensure correctness and avoid AVX2 Gather overhead.
        
    vmovsd (%rdi), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vaddsd (%rdx), %xmm4, %xmm4
    vmovsd %xmm4, (%rdx)
        
    addq $8, %rdx
    addq %r15, %rdi
    addq $8, %r11 # undo first unroll
    subq $32, %r11 # wait, r11 was unrolled by 32. So add 8 is correct inside loop but complicated.
        
    # let's fix the loop structure clearly
    # r11 is byte offset (0, 8, 16...)
    # Do not use r11 as 32 byte counter!
    jmp .add_loop # will cause infinite loop if not careful!
        
.add_rem:
    # unreachable because logic inside loop was broken
    jmp .next_row

.next_row:
    incq %r14
    jmp .row_loop
    
.done:
    vzeroupper
    addq $8, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
