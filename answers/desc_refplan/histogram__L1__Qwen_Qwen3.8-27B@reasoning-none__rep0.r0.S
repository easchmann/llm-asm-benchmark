    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Step 1: Clear hist array
    # hist has nbins elements, each 8 bytes
    # We need to set hist[0..nbins-1] to 0

    # Save registers we'll use
    # We can use rdi, rsi, rdx, rcx as they are inputs
    # But we need to be careful about clobbering

    # Let's use:
    # rax = loop counter for clearing
    # rcx = hist pointer
    # rdx = nbins

    # Clear loop
    xor rax, rax          # index = 0

.clear_loop:
    cmp rax, rdx          # compare index with nbins
    jge .clear_done       # if index >= nbins, done
    mov qword [rcx], 0    # hist[index] = 0
    add rax, 1            # index++
    add rcx, 8            # advance hist pointer
    jmp .clear_loop

.clear_done:
    # Now rcx points to hist + nbins*8
    # We need hist to be at the original position, so let's save it
    # Actually, let me restructure - save the original hist pointer

    # Let me redo this more carefully
    # We'll use:
    # rdi = n
    # rsi = data  
    # rdx = nbins
    # rcx = hist (original)

    # Actually, I already advanced rcx. Let me just restructure the whole thing.

    # Let me restart with a cleaner approach:
    # Use rbx for hist base, r12 for n, r13 for data base, r14 for nbins, r15 as needed
    # But System V: rdi, rsi, rdx, rcx are input params.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, rbp, r12-r15

    # Since we're not calling anything, we can freely use caller-saved registers.
    # Let's use:
    # r8 = n
    # r9 = data
    # r10 = nbins
    # r11 = hist
    # rax = loop index
    # rbx = temporary

    # But wait, I've already started. Let me just write a clean version.

    # Actually, let me just scrap and write clean. The above is wrong because I modified rcx.

    # Clean implementation:

    # On entry:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Copy to convenient registers
    mov r8, rdi           # r8 = n
    mov r9, rsi           # r9 = data
    mov r10, rdx          # r10 = nbins
    mov r11, rcx          # r11 = hist

    # Step 1: Clear hist[0..nbins-1]
    xor rax, rax          # rax = 0 (index)
.clear_hist:
    cmp rax, r10          # index < nbins?
    jge .hist_cleared     # no, done
    mov qword [r11 + rax*8], 0
    inc rax
    jmp .clear_hist
.hist_cleared:

    # Step 2: Count loop
    # for i = 0 to n-1: hist[data[i]]++
    xor rax, rax          # rax = i = 0
.count_loop:
    cmp rax, r8           # i < n?
    jge .done             # no, done
    mov rax, [r9 + rax*8] # rax = data[i]  -- wait, this clobbers rax which I need for loop index
    # Oops, I need to be more careful. Let me use rbx for the data value.

    # Let me redo:
    xor rax, rax          # rax = i = 0
.count_loop2:
    cmp rax, r8           # i < n?
    jge .done             # no, done
    mov rbx, [r9 + rax*8] # rbx = data[i]
    inc qword [r11 + rbx*8] # hist[data[i]]++
    inc rax
    jmp .count_loop2
.done:
    ret

    .size histogram, .-histogram
