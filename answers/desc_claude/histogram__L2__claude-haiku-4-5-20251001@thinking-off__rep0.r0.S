.section .text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n
# rsi = data
# rdx = nbins
# rcx = hist

histogram:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = data
    mov %rdx, %rbx        # rbx = nbins
    
    # First, initialize hist to all zeros
    xor %rax, %rax        # rax = 0
    xor %r8, %r8          # r8 = loop counter
    
    # Zero out hist array: hist[i] = 0 for i in [0, nbins)
.L_init_loop:
    cmp %r8, %rbx
    jle .L_init_done
    mov %rax, (%rcx, %r8, 8)
    inc %r8
    jmp .L_init_loop
    
.L_init_done:
    # Now iterate through data and increment hist bins
    xor %r8, %r8          # r8 = data index
    
.L_data_loop:
    cmp %r8, %r12
    jle .L_data_done
    
    # Load data[i]
    mov (%r13, %r8, 8), %rax
    
    # Increment hist[data[i]]
    inc (%rcx, %rax, 8)
    
    inc %r8
    jmp .L_data_loop
    
.L_data_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
