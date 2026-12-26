.section .text
.globl histogram
.type histogram, @function
histogram:
    # Save hist pointer in r10 (volatile, no need to preserve)
    mov r10, rcx          # r10 = hist

    # Save n and data pointer in r8, r9 (volatile)
    mov r8, rdi           # r8 = n
    mov r9, rsi           # r9 = data

    # Zero hist array using rep stosq
    # rdi = hist, rcx = nbins, rax = 0
    mov rdi, r10
    mov rcx, rdx
    xor rax, rax
    cld                   # ensure direction flag is clear
    rep stosq

    # Restore n and data pointer for main loop
    mov rdi, r8           # rdi = n
    mov rsi, r9           # rsi = data

    # Main counting loop
    test rdi, rdi
    jz .Ldone
.Lloop:
    mov rax, [rsi]                # load value from data (0 <= value < nbins)
    add qword ptr [r10 + rax*8], 1  # increment hist[value]
    add rsi, 8                    # advance data pointer
    dec rdi
    jnz .loop
.Ldone:
    ret
.size histogram, .-histogram
